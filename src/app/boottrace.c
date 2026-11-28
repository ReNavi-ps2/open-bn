/*
 * Startup timing marks: time from main() to the first frame and to the menu,
 * to measure the boot of bn; with BN_PERFTRACE also page loads and the VRAM
 * statistics of each second, for the whole session (boottrace.h).
 */

#include <stdio.h>
#include <stdlib.h>
#include <sys/time.h>
#include <unistd.h>

#include "boottrace.h"
#include "gfx/tm.h"
#include "fw/fw_gsdev.h"
#include "lib/mymalloc.h"
#include "lib/mymalloc2.h"

extern int g_gmPacketTrace, g_gmPacketDbufPeak, g_gmPacketHeapPeak, g_gmPacketDbufSize, g_gmPacketHeapSize;
extern int g_fwPkChainPeak, g_fwPkChainHalf;

#define BOOTTRACE_FLAG_FILE "/opt1/debug_boottrace"
#define PERFTRACE_FLAG_FILE "/opt1/debug_perftrace"
#define BOOTTRACE_LIMIT_MS 60000

static int s_on;
static int s_perf; /* BN_PERFTRACE: no time limit, statistics of the frames */
static int s_fontMgr, s_texMgr;
static long s_statMs; /* start of the second being counted */
static int s_statFrames;
static int s_statFontGen, s_statTexGen;
static unsigned int s_statUpload;
static unsigned int s_statIdle;
static struct timeval s_t0;
static double s_uptime0; /* /proc/uptime at s_t0 */
static int s_framePending;
static char s_frameLabel[160];

void bootTraceInit(void)
{
	FILE *fp;

	s_perf = getenv("BN_PERFTRACE") != 0 || access(PERFTRACE_FLAG_FILE, F_OK) == 0;
	g_gmPacketTrace = s_perf;
	s_on = s_perf || getenv("BN_BOOTTRACE") != 0 || access(BOOTTRACE_FLAG_FILE, F_OK) == 0;
	if (!s_on)
		return;
	gettimeofday(&s_t0, 0);
	fp = fopen("/proc/uptime", "r");
	if (fp) {
		if (fscanf(fp, "%lf", &s_uptime0) != 1)
			s_uptime0 = 0;
		fclose(fp);
	}
	bootTrace("main");
}

/* Milliseconds since bootTraceInit, -1 when the marks are off or over. */
static long bootTraceMs(void)
{
	struct timeval t;
	long ms;

	if (!s_on)
		return -1;
	gettimeofday(&t, 0);
	ms = (t.tv_sec - s_t0.tv_sec) * 1000 + (t.tv_usec - s_t0.tv_usec) / 1000;
	if (ms > BOOTTRACE_LIMIT_MS && !s_perf) {
		s_on = 0;
		return -1;
	}
	return ms;
}

void bootTrace(const char *label)
{
	long ms = bootTraceMs();

	if (ms < 0)
		return;
	fprintf(stderr, "bn-boot %8.2f %6ld %s\n", s_uptime0 + ms / 1000.0, ms, label);
}

void bootTraceWindow(const char *uri)
{
	if (!s_on)
		return;
	snprintf(s_frameLabel, sizeof(s_frameLabel), "window %s", uri ? uri : "");
	bootTrace(s_frameLabel);
	snprintf(s_frameLabel, sizeof(s_frameLabel), "frame after window %s", uri ? uri : "");
	s_framePending = 1;
}

int bootTracePerf(void)
{
	return s_perf;
}

void bootTraceSetTexManagers(int fontMgr, int texMgr)
{
	s_fontMgr = fontMgr;
	s_texMgr = texMgr;
	if (s_perf) {
		s_statFontGen = tmGetFlushCount(fontMgr);
		s_statTexGen = tmGetFlushCount(texMgr);
		s_statUpload = g_tmUploadBlocks;
		s_statIdle = g_fwGsIdleVblanks;
		s_statMs = bootTraceMs();
	}
}

/* Peaks of the fixed heaps in /dev/ps2mem (KB: peak/size), when one of them grows: textures (myMalloc), glyph
   pool (myMalloc2) with the regions they added, double buffer and heap of gm_packet, chain of fw_pk; refused allocations. */
static void perfMemStats(void)
{
	static int last;
	unsigned t1, t2;
	int u1, p1, f1, g1, u2, p2, f2, g2, sum;

	myMalloc_Stats(&t1, &u1, &p1, &f1, &g1);
	myMalloc2_Stats(&t2, &u2, &p2, &f2, &g2);
	sum = p1 + p2 + g_gmPacketDbufPeak + g_gmPacketHeapPeak + g_fwPkChainPeak + f1 + f2 + g1 + g2;
	if (sum == last)
		return;
	last = sum;
	fprintf(stderr,
	    "bn-mem tex %d/%u (now %d, fails %d, grows %d), glyphs %d/%u (now %d, fails %d, grows %d), gm dbuf %d/%d heap %d/%d, chain %d/%d\n",
	    p1 / 1024, t1 / 1024, u1 / 1024, f1, g1, p2 / 1024, t2 / 1024, u2 / 1024, f2, g2, g_gmPacketDbufPeak / 1024,
	    g_gmPacketDbufSize / 1024, g_gmPacketHeapPeak / 1024, g_gmPacketHeapSize / 1024, g_fwPkChainPeak / 1024,
	    g_fwPkChainHalf / 1024);
}

/* Once a second: frames drawn, vertical blanks with no frame to show, wraps of the VRAM rings of the glyphs and of
   the shared textures (generations of tmGetFlushCount) and KB sent to VRAM. */
static void perfFrameStats(void)
{
	long ms;
	int fontGen, texGen;

	s_statFrames++;
	if (g_tmTraceUploads) {
		g_tmTraceUploads = 0;
		fprintf(stderr, "bn-perf upload end of frame\n");
	}
	ms = bootTraceMs();
	if (ms - s_statMs < 1000)
		return;
	fontGen = tmGetFlushCount(s_fontMgr);
	texGen = tmGetFlushCount(s_texMgr);
	fprintf(stderr, "bn-perf %6ld frames %d in %ld ms, idle vblanks %u, wraps font %d tex %d, upload %u KB\n", ms,
	    s_statFrames, ms - s_statMs, g_fwGsIdleVblanks - s_statIdle, fontGen - s_statFontGen, texGen - s_statTexGen,
	    (g_tmUploadBlocks - s_statUpload) / 4);
	perfMemStats();
	s_statFrames = 0;
	s_statMs = ms;
	s_statFontGen = fontGen;
	s_statTexGen = texGen;
	s_statUpload = g_tmUploadBlocks;
	s_statIdle = g_fwGsIdleVblanks;
	/* touch /tmp/bn_tmdump: the textures sent during the next frame */
	if (unlink("/tmp/bn_tmdump") == 0) {
		fprintf(stderr, "bn-perf upload start of frame\n");
		g_tmTraceUploads = 1;
	}
}

void bootTraceFrame(void)
{
	if (s_perf && s_fontMgr > 0 && s_texMgr > 0)
		perfFrameStats();
	if (!s_framePending)
		return;
	s_framePending = 0;
	bootTrace(s_frameLabel);
}
