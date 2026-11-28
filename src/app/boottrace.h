/*
 * Startup timing marks (boottrace.c): off unless BN_BOOTTRACE is set in the
 * environment or the file /opt1/debug_boottrace exists.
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
   60 s after main(). */
void bootTrace(const char *label);

/* A mark with the URI of a window just created, then one mark at the end of
   the next frame (bootTraceFrame). */
void bootTraceWindow(const char *uri);

/* Called at the end of each frame: the mark of the frame that follows a
   bootTraceWindow. */
void bootTraceFrame(void);

#ifdef __cplusplus
}
#endif

#endif
