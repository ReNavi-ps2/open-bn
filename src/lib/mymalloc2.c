/*
 * myMalloc2_*: the same K&R allocator as myMalloc_* (mymalloc.c) with
 * 128-byte units, serialized by a pthread mutex.
 */

#include <pthread.h>
#include "mymalloc2.h"

typedef struct Header2 {
	struct Header2 *ptr;
	unsigned size;
	unsigned char pad[120];
} Header2; /* size = 0x80: the allocation unit */

static Header2 *freep2 = 0;
static void *heap_base2 = 0;
static void *heap_cur2 = 0;  /* unused, but part of the layout */
static unsigned heap_size2 = 0;
static int used2 = 0;
static int peak2 = 0;
static unsigned total2; /* size of the arena */
static int fails2; /* allocations refused */
static void *(*growFn2)(unsigned size); /* more arena when the first is full */
static unsigned growChunk2;
static int grows2;
static Header2 base2;
static pthread_mutex_t mutex2;

static Header2 *myMalloc2_Grow(unsigned nu);

void myMalloc2_InitHeap(void *heap, unsigned size)
{
	size = (size >> 7) << 7;
	freep2 = 0;
	heap_base2 = heap;
	heap_cur2 = heap;
	heap_size2 = size;
	total2 = size;
	pthread_mutex_init(&mutex2, 0);
}

void *myMalloc2_Malloc(unsigned size)
{
	void *p;
	unsigned rounded;

	pthread_mutex_lock(&mutex2);
	p = myMalloc2_Malloc_(size + 128);
	if (p == 0)
		goto fail;
	rounded = ((size + 255) >> 7) << 7;
	used2 += rounded;
	*(unsigned *)p = rounded;
	if (peak2 < used2)
		peak2 = used2;
	pthread_mutex_unlock(&mutex2);
	return (char *)p + 128;
fail:
	fails2++;
	pthread_mutex_unlock(&mutex2);
	return 0;
}

void myMalloc2_Free(void *ptr)
{
	unsigned rounded;

	if (ptr == 0)
		return;
	ptr = (char *)ptr - 128;
	rounded = *(unsigned *)ptr;
	pthread_mutex_lock(&mutex2);
	used2 -= rounded;
	myMalloc2_Free_(ptr);
	pthread_mutex_unlock(&mutex2);
}

void *_stdMalloc2(unsigned size)
{
	return myMalloc2_Malloc(size);
}

void _stdFree2(void *ptr)
{
	myMalloc2_Free(ptr);
}

void *myMalloc2_Malloc_(unsigned nbytes)
{
	Header2 *p, *prevp;
	unsigned nunits;

	nunits = (nbytes + sizeof(Header2) - 1) / sizeof(Header2) + 1;
	if ((prevp = freep2) == 0) {
		base2.ptr = freep2 = prevp = &base2;
		base2.size = 0;
	}
	for (p = prevp->ptr;; prevp = p, p = p->ptr) {
		if (p->size >= nunits) {
			if (p->size == nunits)
				prevp->ptr = p->ptr;
			else {
				p->size -= nunits;
				p += p->size;
				p->size = nunits;
			}
			freep2 = prevp;
			return (void *)(p + 1);
		}
		if (p == freep2) {
			if ((p = myMalloc2_Grow(nunits)) == 0)
				return 0;
		}
	}
}

void myMalloc2_Free_(void *ap)
{
	Header2 *bp, *p;

	bp = (Header2 *)ap - 1;
	for (p = freep2; !(bp > p && bp < p->ptr); p = p->ptr) {
		if (p == p->ptr)
			break;
		if (p < p->ptr)
			continue;
		if (bp > p || bp < p->ptr)
			break;
	}
	if (bp + bp->size == p->ptr) {
		bp->size += p->ptr->size;
		bp->ptr = p->ptr->ptr;
	} else
		bp->ptr = p->ptr;
	if (p + p->size == bp) {
		p->size += bp->size;
		p->ptr = bp->ptr;
	} else
		p->ptr = bp;
	freep2 = p;
}

/* K&R morecore: the arena of myMalloc2_InitHeap first, then (myMalloc2_SetGrow)
 * one more region of at least the chunk for each time the free list has no
 * room for nu units. The regions are never adjacent (each is followed by its
 * DMemInfo), so a block never spans two of them. */
static Header2 *myMalloc2_Grow(unsigned nu)
{
	Header2 *p;
	unsigned units, size;

	if (heap_size2 != 0 && (p = (Header2 *)heap_base2) != 0) {
		units = heap_size2 >> 7;
		p->size = units;
		myMalloc2_Free_(p + 1);
		heap_size2 = 0;
		heap_base2 = 0;
		return freep2;
	}
	if (growFn2 == 0)
		return 0;
	size = ((nu + 1) * sizeof(Header2) + 0xfff) & ~0xfff;
	if (size < growChunk2)
		size = growChunk2;
	p = (Header2 *)growFn2(size);
	if (p == 0)
		return 0;
	p->size = size >> 7;
	myMalloc2_Free_(p + 1);
	total2 += size;
	grows2++;
	return freep2;
}

/* Where to take more arena when the first one is full: fn(size) returns
   memory for DMA (DMemAlloc), at least chunk bytes at a time. */
void myMalloc2_SetGrow(void *(*fn)(unsigned size), unsigned chunk)
{
	growFn2 = fn;
	growChunk2 = chunk;
}

/* Size of the arenas, bytes in use and the peak, allocations refused,
   regions added (BN_PERFTRACE). */
void myMalloc2_Stats(unsigned *total, int *used, int *peak, int *fails, int *grows)
{
	*grows = grows2;
	*total = total2;
	*used = used2;
	*peak = peak2;
	*fails = fails2;
}
