/*
 * Startup timing marks: time from main() to the first frame and to the menu,
 * to measure the boot of bn (boottrace.h).
 */

#include <stdio.h>
#include <stdlib.h>
#include <sys/time.h>
#include <unistd.h>

#include "boottrace.h"

#define BOOTTRACE_FLAG_FILE "/opt1/debug_boottrace"
#define BOOTTRACE_LIMIT_MS 60000

static int s_on;
static struct timeval s_t0;
static double s_uptime0; /* /proc/uptime at s_t0 */
static int s_framePending;
static char s_frameLabel[160];

void bootTraceInit(void)
{
	FILE *fp;

	s_on = getenv("BN_BOOTTRACE") != 0 || access(BOOTTRACE_FLAG_FILE, F_OK) == 0;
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
	if (ms > BOOTTRACE_LIMIT_MS) {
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

void bootTraceFrame(void)
{
	if (!s_framePending)
		return;
	s_framePending = 0;
	bootTrace(s_frameLabel);
}
