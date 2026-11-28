/*
 * Startup timing marks (boottrace.c): off unless BN_BOOTTRACE is set in the
 * environment or the file /opt1/debug_boottrace exists. BN_PERFTRACE (or
 * /opt1/debug_perftrace) turns them on for the whole session, with the page
 * loads and a "bn-perf" line of VRAM statistics each second.
 */

#ifndef BOOTTRACE_H
#define BOOTTRACE_H

#ifdef __cplusplus
extern "C" {
#endif

/* Decides whether the marks are on and takes the time origin; called first
   in main(). */
void bootTraceInit(void);

/* Writes "bn-boot <uptime s> <ms since main> <label>" to stderr: the uptime
   is the clock of /proc/uptime, as in the boot time log of rc.bn. Marks stop
   60 s after main(), unless BN_PERFTRACE. */
void bootTrace(const char *label);

/* A mark with the URI of a window just created, then one mark at the end of
   the next frame (bootTraceFrame). */
void bootTraceWindow(const char *uri);

/* Called at the end of each frame: the mark of the frame that follows a
   bootTraceWindow. */
void bootTraceFrame(void);

/* Nonzero with BN_PERFTRACE: the marks of page loads (thxmlloader.cpp). */
int bootTracePerf(void);

/* The texture managers of the glyphs (PLTM) and of the shared textures, for
   the statistics of BN_PERFTRACE. */
void bootTraceSetTexManagers(int fontMgr, int texMgr);

#ifdef __cplusplus
}
#endif

#endif
