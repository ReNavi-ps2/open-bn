/*
 * The wait for the vertical blank at the end of a frame (fwPkSyncV, src/fw/
 * fw_gsdev.c): fwEvSyncWaitPending of src/fw/fw_ev.c waits only when no
 * vertical blank came since the last wait. The events are fed with
 * fwEvDispatchCount, as the sync thread does with the counts of /dev/ps2event.
 *
 * The frame loop test runs the real event tables with a model of the rest:
 * a vertical blank thread whose callback kicks the closed half of the chain
 * as fwGsFlipRegDBuf_cb does (double buffer flag 1: nothing when the chain is
 * not ready), a GS thread that draws a kicked half and sends FINISH, and the
 * loop of appFrameLoop (close the half and switch to the other one, wait for
 * the vertical blank, build, fwPkWaitDma). The half the loop switches to must
 * never be waiting for its kick or in the DMA; a frame longer than a vertical
 * blank must not cost two any more.
 */

#include <stdio.h>
#include <string.h>
#include <pthread.h>
#include <unistd.h>
#include "unity.h"
#include "fw/fw_ev.h"
#include "support/testutil.h"

static int s_callbacks;

static void countCallback(void)
{
	s_callbacks++;
}

/* A thread that dispatches `count` vertical blanks after `delayMs`. */
struct LateEvent {
	int delayMs;
	int which;
	int count;
};

static void *lateEventThread(void *arg)
{
	LateEvent *e = (LateEvent *)arg;

	usleep(e->delayMs * 1000);
	fwEvDispatchCount(e->which, e->count);
	return 0;
}

void setUp(void)
{
	fwEvInitTables();
	s_callbacks = 0;
}

void tearDown(void)
{}

/* No vertical blank since the last wait: the frame was on time, it waits. */
static void test_waits_for_next_vblank(void)
{
	LateEvent e = { 120, PS2EV_N_VBSTART, 1 };
	pthread_t th;
	int missed = -1, count;
	long t0;

	fwEvRegistCbfunc(PS2EV_N_VBSTART, (int)countCallback);
	pthread_create(&th, 0, lateEventThread, &e);
	t0 = nowMs();
	count = fwEvSyncWaitPending(PS2EV_N_VBSTART, &missed);
	TEST_ASSERT_GREATER_OR_EQUAL(100, nowMs() - t0);
	pthread_join(th, 0);
	TEST_ASSERT_EQUAL(1, count);
	TEST_ASSERT_EQUAL(0, missed);
	TEST_ASSERT_EQUAL(1, s_callbacks);
}

/* A vertical blank came while the frame was built: no wait, and the count is
   cleared, so the next frame waits again (no backlog of skipped waits). */
static void test_late_frame_does_not_wait(void)
{
	LateEvent e = { 120, PS2EV_N_VBSTART, 1 };
	pthread_t th;
	int missed = -1, count;
	long t0;

	fwEvRegistCbfunc(PS2EV_N_VBSTART, (int)countCallback);
	fwEvDispatchCount(PS2EV_N_VBSTART, 3);
	t0 = nowMs();
	count = fwEvSyncWaitPending(PS2EV_N_VBSTART, &missed);
	TEST_ASSERT_LESS_THAN(50, nowMs() - t0);
	TEST_ASSERT_EQUAL(3, count);
	TEST_ASSERT_EQUAL(3, missed);

	pthread_create(&th, 0, lateEventThread, &e);
	t0 = nowMs();
	count = fwEvSyncWaitPending(PS2EV_N_VBSTART, &missed);
	TEST_ASSERT_GREATER_OR_EQUAL(100, nowMs() - t0);
	pthread_join(th, 0);
	TEST_ASSERT_EQUAL(1, count);
	TEST_ASSERT_EQUAL(0, missed);
}

/* The flip callback runs at every vertical blank, whether the frame waited
   or not (the count is reset to 0, below the target of 1). */
static void test_callback_every_vblank(void)
{
	int missed, i;

	fwEvRegistCbfunc(PS2EV_N_VBSTART, (int)countCallback);
	for (i = 0; i < 5; i++) {
		fwEvDispatchCount(PS2EV_N_VBSTART, 1);
		if (i & 1)
			fwEvSyncWaitPending(PS2EV_N_VBSTART, &missed);
	}
	TEST_ASSERT_EQUAL(5, s_callbacks);
}

/* Sony's wait (the default; BN_VSYNC_LATE turns it off): waits for the next vertical blank even
   when one came during the frame. */
static void test_strict_waits_when_late(void)
{
	LateEvent e = { 120, PS2EV_N_VBSTART, 1 };
	pthread_t th;
	long t0;
	int count;

	fwEvRegistCbfunc(PS2EV_N_VBSTART, (int)countCallback);
	fwEvDispatchCount(PS2EV_N_VBSTART, 1);
	pthread_create(&th, 0, lateEventThread, &e);
	t0 = nowMs();
	count = fwEvSyncWait(PS2EV_N_VBSTART, 0);
	TEST_ASSERT_GREATER_OR_EQUAL(100, nowMs() - t0);
	pthread_join(th, 0);
	TEST_ASSERT_EQUAL(2, count);
}

/* ---- The frame loop model ---- */

enum {
	HALF_FREE,
	HALF_BUILDING,
	HALF_CLOSED,
	HALF_DMA
};

#define VBLANK_MS 50
#define GS_MS 15

static pthread_mutex_t s_mtx = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t s_gsCond = PTHREAD_COND_INITIALIZER;
static int s_half[2];
static int s_cur;          /* the half being built */
static int s_ready;        /* g_fwPkReadyFlag */
static int s_gsHalf;       /* half to draw, -1 none */
static int s_kicks;
static int s_violations;
static int s_idle;         /* vertical blanks with nothing to kick */
static int s_stop;

/* fwGsFlipRegDBuf_cb + fwPk_kickImpl, flag 1: kicks the closed half only. */
static void flipKickCallback(void)
{
	int h;

	pthread_mutex_lock(&s_mtx);
	if (s_ready) {
		h = 1 - s_cur;
		if (s_half[h] != HALF_CLOSED)
			s_violations++;
		s_ready = 0;
		fwEvClearCounterAll(PS2EV_N_FINISH);
		s_half[h] = HALF_DMA;
		s_gsHalf = h;
		s_kicks++;
		pthread_cond_signal(&s_gsCond);
	} else {
		s_idle++;
	}
	pthread_mutex_unlock(&s_mtx);
}

static void *vblankThread(void *)
{
	long next = nowMs() + VBLANK_MS;
	long d;

	while (!s_stop) {
		d = next - nowMs();
		if (d > 0)
			usleep(d * 1000);
		next += VBLANK_MS;
		fwEvDispatchCount(PS2EV_N_VBSTART, 1);
	}
	return 0;
}

static void *gsThread(void *)
{
	int h;

	pthread_mutex_lock(&s_mtx);
	while (!s_stop) {
		if (s_gsHalf < 0) {
			pthread_cond_wait(&s_gsCond, &s_mtx);
			continue;
		}
		h = s_gsHalf;
		s_gsHalf = -1;
		pthread_mutex_unlock(&s_mtx);
		usleep(GS_MS * 1000);
		pthread_mutex_lock(&s_mtx);
		s_half[h] = HALF_FREE;
		pthread_mutex_unlock(&s_mtx);
		fwEvDispatchCount(PS2EV_N_FINISH, 1);
		pthread_mutex_lock(&s_mtx);
	}
	pthread_mutex_unlock(&s_mtx);
	return 0;
}

/* fwPkFlipChainBuf: closes the half built, switches to the other one. */
static void closeAndSwitch(void)
{
	pthread_mutex_lock(&s_mtx);
	s_half[s_cur] = HALF_CLOSED;
	s_ready = 1;
	s_cur = 1 - s_cur;
	if (s_half[s_cur] != HALF_FREE)
		s_violations++;
	s_half[s_cur] = HALF_BUILDING;
	pthread_mutex_unlock(&s_mtx);
}

struct LoopResult {
	int frames;
	int kicks;
	int vblanks;
	int idle;
};

/* `frames` frames of `cpuMs` each; strict: Sony's wait. */
static LoopResult runLoop(int frames, int cpuMs, int strict)
{
	pthread_t vb, gs;
	LoopResult r;
	long t0;
	int i, missed;

	memset(&r, 0, sizeof(r));
	s_half[0] = HALF_BUILDING;
	s_half[1] = HALF_FREE;
	s_cur = 0;
	s_ready = 0;
	s_gsHalf = -1;
	s_kicks = 0;
	s_violations = 0;
	s_idle = 0;
	s_stop = 0;
	fwEvRegistCbfunc(PS2EV_N_VBSTART, (int)flipKickCallback);
	fwEvRegistCbfunc(PS2EV_N_FINISH, 0);
	pthread_create(&gs, 0, gsThread, 0);
	pthread_create(&vb, 0, vblankThread, 0);

	t0 = nowMs();
	for (i = 0; i < frames; i++) {
		closeAndSwitch();                                    /* fwPkSyncV */
		if (strict)
			fwEvSyncWait(PS2EV_N_VBSTART, 0);
		else
			fwEvSyncWaitPending(PS2EV_N_VBSTART, &missed);
		usleep(cpuMs * 1000);                                /* the frame */
		fwEvSyncWait(PS2EV_N_FINISH, 1);                     /* fwPkWaitDma */
	}
	r.vblanks = (nowMs() - t0) / VBLANK_MS;

	pthread_mutex_lock(&s_mtx);
	s_stop = 1;
	pthread_cond_signal(&s_gsCond);
	pthread_mutex_unlock(&s_mtx);
	pthread_join(vb, 0);
	pthread_join(gs, 0);
	r.frames = frames;
	r.kicks = s_kicks;
	r.idle = s_idle;
	printf("    cpu %d ms, %s: %d frames in %d vblanks, %d kicks, %d idle vblanks, %d violations\n", cpuMs,
	    strict ? "strict" : "new", r.frames, r.vblanks, r.kicks, r.idle, s_violations);
	TEST_ASSERT_EQUAL_MESSAGE(0, s_violations, "a half reused before its DMA");
	return r;
}

/* A frame that fits in a vertical blank: one frame per vertical blank both
   ways, no vertical blank without a frame. */
static void test_loop_fast_frames(void)
{
	LoopResult s = runLoop(20, 20, 1);
	LoopResult n = runLoop(20, 20, 0);

	TEST_ASSERT_LESS_OR_EQUAL(s.frames + 3, s.vblanks);
	TEST_ASSERT_GREATER_OR_EQUAL(s.frames - 1, s.vblanks);
	TEST_ASSERT_LESS_OR_EQUAL(n.frames + 3, n.vblanks);
	TEST_ASSERT_LESS_OR_EQUAL(1, s.idle);
	TEST_ASSERT_LESS_OR_EQUAL(1, n.idle);
}

/* A frame a bit longer than a vertical blank: Sony's wait takes two vertical
   blanks a frame (one of them idle), the new one about the time of the frame
   (PCSX2 runs the guest slower than the 65 ms asked: a margin of 10 %). */
static void test_loop_slow_frames(void)
{
	LoopResult s = runLoop(20, 65, 1);
	LoopResult n = runLoop(20, 65, 0);

	TEST_ASSERT_GREATER_OR_EQUAL(2 * s.frames - 1, s.vblanks);
	TEST_ASSERT_GREATER_OR_EQUAL(s.frames - 2, s.idle);
	TEST_ASSERT_LESS_THAN(s.vblanks * 9 / 10, n.vblanks);
	TEST_ASSERT_LESS_THAN(s.idle, n.idle);
}

extern "C" int __wrap_main(int, char **)
{
	startTests();
	UNITY_BEGIN();
	RUN_TEST(test_waits_for_next_vblank);
	RUN_TEST(test_late_frame_does_not_wait);
	RUN_TEST(test_callback_every_vblank);
	RUN_TEST(test_strict_waits_when_late);
	RUN_TEST(test_loop_fast_frames);
	RUN_TEST(test_loop_slow_frames);
	return UNITY_END();
}
