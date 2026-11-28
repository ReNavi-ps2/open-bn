/*
 * The heaps of the textures and of the glyphs (src/lib/mymalloc.c,
 * mymalloc2.c) over /dev/ps2mem (src/fw/dmem.c): they start with a small
 * arena and add regions with DMemAlloc when it is full (myMalloc_SetGrow).
 * A block must stay inside one region, because the DMA of a texture takes
 * the physical pages of the region that DMemFindHitArea finds for its start.
 * DMemAlloc must return 0, not crash, when the mmap fails.
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include "unity.h"
#include "fw/dmem.h"
#include "lib/mymalloc.h"
#include "lib/mymalloc2.h"
#include "support/testutil.h"

static void *s_arena;

void setUp(void)
{}

void tearDown(void)
{}

/* The block [p, p + size) lies in one region of DMem. */
static void assertOneRegion(void *p, unsigned size)
{
	struct DMemInfo *a = DMemFindHitArea((int)p);
	struct DMemInfo *b = DMemFindHitArea((int)p + size - 1);

	TEST_ASSERT_NOT_NULL(a);
	TEST_ASSERT_EQUAL_PTR(a, b);
}

static int grows1(void)
{
	unsigned t;
	int u, p, f, g;

	myMalloc_Stats(&t, &u, &p, &f, &g);
	return g;
}

static int fails1(void)
{
	unsigned t;
	int u, p, f, g;

	myMalloc_Stats(&t, &u, &p, &f, &g);
	return f;
}

/* Without a grow function a full arena refuses, as with Sony. */
static void test_no_grow_refuses(void)
{
	int f = fails1();

	myMalloc_InitHeap(s_arena, 0x10000);
	myMalloc_SetGrow(0, 0);
	TEST_ASSERT_NOT_NULL(myMalloc_Malloc(0xc000));
	TEST_ASSERT_NULL(myMalloc_Malloc(0xc000));
	TEST_ASSERT_EQUAL_INT(f + 1, fails1());
}

/* A full arena takes one more region of the chunk; a request larger than the
   chunk gets a region of its own size. */
static void test_grows_when_full(void)
{
	int g = grows1();
	void *a, *b, *c;

	myMalloc_InitHeap(s_arena, 0x10000);
	myMalloc_SetGrow(DMemAlloc, 0x20000);
	a = myMalloc_Malloc(0xc000);
	TEST_ASSERT_NOT_NULL(a);
	TEST_ASSERT_EQUAL_INT(g, grows1());
	b = myMalloc_Malloc(0xc000);
	TEST_ASSERT_NOT_NULL(b);
	TEST_ASSERT_EQUAL_INT(g + 1, grows1());
	c = myMalloc_Malloc(0x30000);
	TEST_ASSERT_NOT_NULL(c);
	TEST_ASSERT_EQUAL_INT(g + 2, grows1());
	assertOneRegion(a, 0xc000);
	assertOneRegion(b, 0xc000);
	assertOneRegion(c, 0x30000);
	memset(a, 1, 0xc000);
	memset(b, 2, 0xc000);
	memset(c, 3, 0x30000);
	TEST_ASSERT_EQUAL_UINT8(1, ((unsigned char *)a)[0xbfff]);
	TEST_ASSERT_EQUAL_UINT8(2, ((unsigned char *)b)[0]);
	myMalloc_Free(b);
	/* the freed room is used before a new region */
	b = myMalloc_Malloc(0x8000);
	TEST_ASSERT_NOT_NULL(b);
	TEST_ASSERT_EQUAL_INT(g + 2, grows1());
	myMalloc_Free(a);
	myMalloc_Free(b);
	myMalloc_Free(c);
}

/* Many blocks of mixed sizes, half freed and allocated again: none spans two
   regions, none overlaps another (each keeps its own pattern). */
static void test_blocks_stay_in_one_region(void)
{
	enum {
		N = 96
	};
	unsigned char *p[N];
	unsigned size[N];
	unsigned char val[N];
	int i, j;

	myMalloc2_InitHeap((char *)s_arena + 0x10000, 0x8000);
	myMalloc2_SetGrow(DMemAlloc, 0x10000);
	srand(13);
	for (int round = 0; round < 3; round++) {
		/* round 0 fills every slot, the next ones the odd slots freed */
		for (i = round ? 1 : 0; i < N; i += round ? 2 : 1) {
			size[i] = 64 + rand() % 6000;
			p[i] = (unsigned char *)myMalloc2_Malloc(size[i]);
			TEST_ASSERT_NOT_NULL(p[i]);
			assertOneRegion(p[i], size[i]);
			val[i] = (unsigned char)(i * 7 + round);
			memset(p[i], val[i], size[i]);
		}
		for (i = 0; i < N; i++)
			for (j = 0; j < (int)size[i]; j += 97)
				TEST_ASSERT_EQUAL_UINT8(val[i], p[i][j]);
		for (i = 1; i < N; i += 2)
			myMalloc2_Free(p[i]);
	}
	for (i = 0; i < N; i += 2)
		myMalloc2_Free(p[i]);
	{
		unsigned t;
		int u, pk, f, g;

		myMalloc2_Stats(&t, &u, &pk, &f, &g);
		TEST_ASSERT_EQUAL_INT(0, u);
		TEST_ASSERT_EQUAL_INT(0, f);
		TEST_ASSERT_GREATER_THAN(0, g);
	}
}

/* A failed mmap (here past the address space limit of the test) gives 0 and
   leaves DMem usable. */
static void test_failed_mmap_returns_zero(void)
{
	void *p;

	TEST_ASSERT_NULL(DMemAlloc(64 * 1024 * 1024));
	p = DMemAlloc(0x4000);
	TEST_ASSERT_NOT_NULL(p);
	assertOneRegion(p, 0x4000);
	TEST_ASSERT_EQUAL_INT(0, DMemFree(p));
}

extern "C" int __wrap_main(int, char **)
{
	startTests();
	DMemInit();
	s_arena = DMemAlloc(0x20000);
	UNITY_BEGIN();
	RUN_TEST(test_no_grow_refuses);
	RUN_TEST(test_grows_when_full);
	RUN_TEST(test_blocks_stay_in_one_region);
	RUN_TEST(test_failed_mmap_returns_zero);
	return UNITY_END();
}
