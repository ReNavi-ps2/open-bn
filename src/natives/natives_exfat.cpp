/*
 * Small/amx private natives "hddExfat*": checks whether an internal HDD needs
 * an exFAT partition next to APA (skipped on virtual HDDs / MMCE / USB / MX4SIO
 * and when /opt0/bn/sysconf/no_exfat exists), and runs ps2hdd asynchronously on
 * a thJob while stopping and restarting pfsd around the sector 0 / APA write.
 */

#include <dirent.h>
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/ioctl.h>
#include <sys/stat.h>
#include <sys/syscall.h>
#include <sys/wait.h>
#include <unistd.h>

#ifndef BLKGETSIZE
#define BLKGETSIZE _IO(0x12, 96)
#endif

#include "amx.h"
#include "fs/bbmount.h"
#include "lib/scepfsd.h"
#include "natives/smallext.h"
#include "thread/thjob.h"

#define NO_EXFAT_FLAG "/opt0/bn/sysconf/no_exfat"
#define HDD_DEV       "/dev/hda"
#define PS2HDD_BIN    "/usr/local/sbin/ps2hdd"
#define PFSD_BIN      "/opt0/bn/pfsd/pfsd"
#define PFSD_SOCK     "/tmp/pfsd"
#define MBRMOUNT_SH   "/etc/rc.d/rc.mbrmount"
#define EXFAT_LOG     "/var/log/exfat_setup.log"

#define APA_MAGIC     0x00415041u
#define APA_FLAG_SUB  0x0001u
#define APA_TYPE_FREE 0x0000u
#define APA_RESV_MAIN 0x2000u
#define MBR_TYPE_JAIL 0x17u

static volatile int s_exfatRunning = 0;
static volatile int s_exfatStatus = 0; /* 0 = running, 1 = ok, -1 = error */
static int s_exfatReqGb = 0;

static unsigned int get_le32(const unsigned char *p)
{
	return (unsigned int)p[0] | ((unsigned int)p[1] << 8) | ((unsigned int)p[2] << 16) | ((unsigned int)p[3] << 24);
}

static unsigned short get_le16(const unsigned char *p)
{
	return (unsigned short)p[0] | ((unsigned short)p[1] << 8);
}

static int read_sectors(int fd, unsigned long long lba, unsigned int count, void *buf)
{
	unsigned long long off = lba * 512ULL;
	unsigned long long res = 0;
	unsigned char *p = (unsigned char *)buf;
	int left = (int)(count * 512U);

	if (syscall(SYS__llseek, fd, (unsigned long)(off >> 32), (unsigned long)(off & 0xffffffffULL), &res, SEEK_SET)
	    < 0)
		return -1;
	while (left > 0) {
		int r = read(fd, p, left);
		if (r < 0 && errno == EINTR)
			continue;
		if (r <= 0)
			return -1;
		p += r;
		left -= r;
	}
	return 0;
}

static int is_vhdd_boot()
{
	const char *paths[2] = { "/proc/vhdd", "/proc/mmcehd" };
	char buf[64];
	int i;

	for (i = 0; i < 2; i++) {
		int fd = open(paths[i], O_RDONLY);
		if (fd >= 0) {
			int n = read(fd, buf, sizeof(buf) - 1);
			close(fd);
			if (n > 6) {
				buf[n] = 0;
				if (strncmp(buf, "image\t", 6) == 0)
					return 1;
			}
		}
	}
	return 0;
}

static int has_exfat_vbr(int fd, unsigned long long lba)
{
	unsigned char sec[512];

	if (read_sectors(fd, lba, 1, sec) < 0)
		return 0;
	return memcmp(sec + 3, "EXFAT   ", 8) == 0;
}

static cell AMX_NATIVE_CALL n_hddExfatQuery(AMX *amx, cell *params)
{
	unsigned char sect0[1024];
	unsigned char hdr[1024];
	unsigned long total_ul = 0;
	unsigned long long total_sects;
	unsigned long long last_used_end = 0;
	unsigned long long avail_sects;
	unsigned int lba = 0;
	int fd;
	int steps = 0;
	int max_gb;
	int disk_gb;
	int ps2_target_gb;
	int apa_used_gb_ceil;
	int def_gb;
	cell *out_total_mb;
	cell *out_apa_mb;
	cell *out_max_gb;
	cell *out_def_gb;

	if (is_vhdd_boot())
		return 0;
	if (access(NO_EXFAT_FLAG, F_OK) == 0)
		return 0;

	fd = open(HDD_DEV, O_RDONLY);
	if (fd < 0)
		return 0;
	if (ioctl(fd, BLKGETSIZE, &total_ul) < 0 || total_ul < 2097152UL) {
		close(fd);
		return 0;
	}
	total_sects = (unsigned long long)total_ul;

	if (read_sectors(fd, 0, 2, sect0) < 0) {
		close(fd);
		return 0;
	}
	if (get_le32(sect0 + 4) != APA_MAGIC || memcmp(sect0 + 0x100, "Sony Computer Entertainment Inc.", 32) != 0) {
		close(fd);
		return 0;
	}

	while (steps++ < 4096) {
		unsigned int magic;
		unsigned int next;
		unsigned int start;
		unsigned int length;
		unsigned short type;
		unsigned short flags;

		if ((unsigned long long)lba + 2ULL > total_sects)
			break;
		if (lba == 0)
			memcpy(hdr, sect0, 1024);
		else if (read_sectors(fd, lba, 2, hdr) < 0)
			break;

		magic = get_le32(hdr + 4);
		if (magic != APA_MAGIC)
			break;
		next = get_le32(hdr + 8);
		start = get_le32(hdr + 0x40);
		length = get_le32(hdr + 0x44);
		type = get_le16(hdr + 0x48);
		flags = get_le16(hdr + 0x4a);

		if (!(flags & APA_FLAG_SUB) && strncmp((const char *)(hdr + 0x10), "__exfat", 7) == 0
		    && length > APA_RESV_MAIN && (unsigned long long)start + APA_RESV_MAIN < total_sects) {
			if (has_exfat_vbr(fd, (unsigned long long)start + APA_RESV_MAIN)) {
				close(fd);
				return 0;
			}
		}
		if (type != APA_TYPE_FREE) {
			unsigned long long end = (unsigned long long)start + (unsigned long long)length;
			if (end > last_used_end)
				last_used_end = end;
		}
		if (next == 0 || next <= lba)
			break;
		lba = next;
	}

	/* Check DOS MBR entries for an existing valid exFAT volume */
	if (sect0[510] == 0x55 && sect0[511] == 0xaa) {
		int i;
		for (i = 0; i < 4; i++) {
			const unsigned char *e = sect0 + 0x1be + i * 16;
			unsigned char mtype = e[4];
			unsigned int mstart = get_le32(e + 8);
			unsigned int mcount = get_le32(e + 12);
			if (mtype != 0 && mtype != MBR_TYPE_JAIL && mcount > 0
			    && (unsigned long long)mstart + (unsigned long long)mcount <= total_sects) {
				if (has_exfat_vbr(fd, (unsigned long long)mstart)) {
					close(fd);
					return 0;
				}
			}
		}
	}
	close(fd);

	avail_sects = total_sects > last_used_end ? total_sects - last_used_end : 0;
	max_gb = (int)(avail_sects / 2097152ULL);
	if (max_gb < 1)
		return 0;

	disk_gb = (int)(total_sects / 2097152ULL);
	ps2_target_gb = disk_gb * 90 / 100;
	if (ps2_target_gb > 130)
		ps2_target_gb = 130;
	apa_used_gb_ceil = (int)((last_used_end + 2097151ULL) / 2097152ULL);
	if (ps2_target_gb < apa_used_gb_ceil)
		ps2_target_gb = apa_used_gb_ceil;

	def_gb = disk_gb - ps2_target_gb;
	if (def_gb < 0)
		def_gb = 0;
	if (def_gb > max_gb)
		def_gb = max_gb;

	amx_GetAddr(amx, params[1], &out_total_mb);
	amx_GetAddr(amx, params[2], &out_apa_mb);
	amx_GetAddr(amx, params[3], &out_max_gb);
	amx_GetAddr(amx, params[4], &out_def_gb);
	*out_total_mb = (cell)(total_sects / 2048ULL);
	*out_apa_mb = (cell)(last_used_end / 2048ULL);
	*out_max_gb = (cell)max_gb;
	*out_def_gb = (cell)def_gb;
	return 1;
}

static int find_pfsd_pid()
{
	DIR *dp = opendir("/proc");
	struct dirent *de;
	char path[64];
	char buf[128];
	int found = -1;

	if (!dp)
		return -1;
	while ((de = readdir(dp)) != 0) {
		FILE *f;
		if (de->d_name[0] < '0' || de->d_name[0] > '9')
			continue;
		sprintf(path, "/proc/%.20s/stat", de->d_name);
		f = fopen(path, "r");
		if (!f)
			continue;
		if (fgets(buf, sizeof(buf), f) && strstr(buf, "(pfsd)"))
			found = atoi(de->d_name);
		fclose(f);
		if (found > 0)
			break;
	}
	closedir(dp);
	return found;
}

static void stop_pfsd()
{
	int pid = find_pfsd_pid();
	int i;

	if (pid <= 0) {
		unlink(PFSD_SOCK);
		return;
	}
	kill(pid, SIGTERM);
	for (i = 0; i < 20; i++) {
		usleep(100000);
		if (kill(pid, 0) < 0)
			break;
	}
	if (kill(pid, 0) == 0) {
		kill(pid, SIGKILL);
		usleep(200000);
	}
	unlink(PFSD_SOCK);
}

static void start_pfsd()
{
	int pid = fork();
	int i;

	if (pid == 0) {
		int fd = open("/dev/null", O_RDWR);
		if (fd >= 0) {
			dup2(fd, 0);
			dup2(fd, 1);
			dup2(fd, 2);
			if (fd > 2)
				close(fd);
		}
		execl(PFSD_BIN, PFSD_BIN, (char *)0);
		_exit(127);
	}
	for (i = 0; i < 30; i++) {
		struct stat st;
		if (stat(PFSD_SOCK, &st) == 0)
			break;
		usleep(100000);
	}
}

static int run_cmd_logged(const char *path, char *const argv[])
{
	int pid = fork();
	int status = 0;

	if (pid < 0)
		return -1;
	if (pid == 0) {
		int fd = open(EXFAT_LOG, O_WRONLY | O_CREAT | O_APPEND, 0644);
		if (fd >= 0) {
			dup2(fd, 1);
			dup2(fd, 2);
			if (fd > 2)
				close(fd);
		}
		execv(path, argv);
		_exit(127);
	}
	if (waitpid(pid, &status, 0) < 0)
		return -1;
	return WIFEXITED(status) ? WEXITSTATUS(status) : -1;
}

static void exfatSetupJob(thJob *job)
{
	int gb = s_exfatReqGb;
	int rc;

	(void)job;
	BBpfsAllUnMounter();
	scepfsExit();
	stop_pfsd();

	if (gb <= 0) {
		char *argv[] = { (char *)PS2HDD_BIN, (char *)"-y", (char *)"-f", (char *)"mbr", (char *)"--jail",
			(char *)0 };
		rc = run_cmd_logged(PS2HDD_BIN, argv);
		if (rc == 0) {
			int fd = open(NO_EXFAT_FLAG, O_WRONLY | O_CREAT | O_TRUNC, 0644);
			if (fd >= 0) {
				write(fd, "0\n", 2);
				fsync(fd);
				close(fd);
			}
		}
	} else {
		char szbuf[32];
		char *argv[9];

		sprintf(szbuf, "%dG", gb);
		argv[0] = (char *)PS2HDD_BIN;
		argv[1] = (char *)"-y";
		argv[2] = (char *)"-f";
		argv[3] = (char *)"exfat";
		argv[4] = szbuf;
		argv[5] = (char *)"--end";
		argv[6] = (char *)"-L";
		argv[7] = (char *)"PS2";
		argv[8] = (char *)0;
		rc = run_cmd_logged(PS2HDD_BIN, argv);
		if (rc == 0)
			unlink(NO_EXFAT_FLAG);
	}

	start_pfsd();
	scepfsInit();

	if (gb > 0 && rc == 0 && access(MBRMOUNT_SH, X_OK) == 0) {
		char *margv[] = { (char *)"/bin/sh", (char *)MBRMOUNT_SH, (char *)0 };
		(void)run_cmd_logged("/bin/sh", margv);
	}

	s_exfatStatus = (rc == 0) ? 1 : -1;
	s_exfatRunning = 0;
}

static bool exfatSetupPoll(thJob *job, void *arg)
{
	(void)job;
	(void)arg;
	return true;
}

static cell AMX_NATIVE_CALL n_hddExfatRunStart(AMX *amx, cell *params)
{
	thJob *job;

	(void)amx;
	if (s_exfatRunning)
		return -1;
	s_exfatReqGb = (int)params[1];
	s_exfatStatus = 0;
	s_exfatRunning = 1;
	job = new thJob(0, exfatSetupJob, exfatSetupPoll, 0);
	job->start();
	job->release();
	return 0;
}

static cell AMX_NATIVE_CALL n_hddExfatSync(AMX *amx, cell *params)
{
	(void)amx;
	(void)params;
	return s_exfatStatus;
}

AMX_NATIVE_INFO smallext_exfat_p[] = {
	{ "hddExfatQuery", n_hddExfatQuery },
	{ "hddExfatRunStart", n_hddExfatRunStart },
	{ "hddExfatSync", n_hddExfatSync },
	{ 0, 0 },
};
