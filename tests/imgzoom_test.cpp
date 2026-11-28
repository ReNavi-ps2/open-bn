/*
 * The bilinear scaling of images (ImgOpQuadPointZoom, src/image/
 * imgopquadpointzoom.cpp) against the original version in double, kept here:
 * the result must be the same bit for bit, enlarging and reducing, RGBA8888
 * and INDEX8, and through OperateImp.
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <math.h>
#include <sys/time.h>
#include "unity.h"
#include "image/imagergba.h"
#include "image/eiclsize.h"
#include "image/imgopquadpointzoom.h"
#include "support/testutil.h"

/* QuadPointZoom before the fixed point, as it was. */
static void refZoom(ImageRGBA *src, ImageRGBA *dst, unsigned dw, unsigned dh)
{
	int xs[4], ys[4], bb[4], gg[4], rr[4], aa[4];
	int wx16, wy16, sb, sg, sr, sa, w;
	unsigned x, y, x0, y0, i, srcW, srcH, dstW, dstH;
	double fx, fy;

	dst->Reconstruct(dw, dh, 255, ImageRGBA::RGBA8888);
	srcW = src->Width();
	srcH = src->Height();
	dstW = dst->Width();
	dstH = dst->Height();
	for (y = 0; y < dstH; y++) {
		fy = (double)(y * srcH) / (double)dstH;
		wy16 = (int)(fy * 16.0);
		y0 = (unsigned)floor(fy);
		ys[0] = ys[1] = y0;
		ys[2] = ys[3] = y0 + 1;
		for (x = 0; x < dstW; x++) {
			sb = sg = sr = sa = 0;
			fx = (double)(x * srcW) / (double)dstW;
			wx16 = (int)(fx * 16.0);
			x0 = (unsigned)floor(fx);
			xs[0] = xs[2] = x0;
			xs[1] = xs[3] = x0 + 1;
			for (i = 0; i < 4; i++) {
				src->GetPixel((unsigned)xs[i] < srcW ? xs[i] : srcW - 1,
				    (unsigned)ys[i] < srcH ? ys[i] : srcH - 1, rr[i], gg[i], bb[i], aa[i]);
				w = (16 - abs(xs[i] * 16 - wx16)) * (16 - abs(ys[i] * 16 - wy16));
				sr += (rr[i] * w) >> 8;
				sg += (gg[i] * w) >> 8;
				sb += (bb[i] * w) >> 8;
				sa += (aa[i] * w) >> 8;
			}
			dst->SetPixel(x, y, sr & 0xff, sg & 0xff, sb & 0xff, sa & 0xff);
		}
	}
}

static ImageRGBA *randomImage(unsigned w, unsigned h, ImageRGBA::pixel_type t, unsigned seed)
{
	ImageRGBA *img = new ImageRGBA(w, h, 255, t);
	unsigned n = w * h * (t == ImageRGBA::INDEX8 ? 1 : 4);
	unsigned char *p = (unsigned char *)img->GetImageBufferPtr();
	unsigned i;

	srand(seed);
	for (i = 0; i < n; i++)
		p[i] = (unsigned char)(rand() >> 7);
	if (t == ImageRGBA::INDEX8) {
		p = (unsigned char *)img->GetClutBufferPtr();
		for (i = 0; i < 1024; i++)
			p[i] = (unsigned char)(rand() >> 7);
	}
	return img;
}

static void checkZoom(unsigned sw, unsigned sh, unsigned dw, unsigned dh, ImageRGBA::pixel_type t)
{
	ImageRGBA *src = randomImage(sw, sh, t, sw * 31 + sh * 7 + dw + dh);
	ImageRGBA ref(1, 1, 255, ImageRGBA::RGBA8888);
	ImageRGBA got(1, 1, 255, ImageRGBA::RGBA8888);
	EiclSize sz(dw, dh);
	char msg[80];

	refZoom(src, &ref, dw, dh);
	TEST_ASSERT_EQUAL_INT(0, ImgOpQuadPointZoom::QuadPointZoom(src, &got, &sz));
	snprintf(msg, sizeof(msg), "%ux%u -> %ux%u type %d", sw, sh, dw, dh, (int)t);
	TEST_ASSERT_EQUAL_UINT_MESSAGE(dw, got.Width(), msg);
	TEST_ASSERT_EQUAL_UINT_MESSAGE(dh, got.Height(), msg);
	TEST_ASSERT_EQUAL_MEMORY_MESSAGE(ref.GetImageBufferPtr(), got.GetImageBufferPtr(), dw * dh * 4, msg);
	delete src;
}

static void test_enlarge_rgba(void)
{
	checkZoom(1, 1, 7, 5, ImageRGBA::RGBA8888);
	checkZoom(3, 2, 640, 448, ImageRGBA::RGBA8888);
	checkZoom(17, 13, 100, 77, ImageRGBA::RGBA8888);
	checkZoom(96, 96, 191, 97, ImageRGBA::RGBA8888);
}

static void test_reduce_rgba(void)
{
	checkZoom(640, 448, 128, 96, ImageRGBA::RGBA8888);
	checkZoom(641, 449, 3, 2, ImageRGBA::RGBA8888);
	checkZoom(300, 7, 299, 6, ImageRGBA::RGBA8888);
	checkZoom(1000, 999, 1, 1, ImageRGBA::RGBA8888);
}

static void test_indexed(void)
{
	checkZoom(37, 41, 128, 128, ImageRGBA::INDEX8);
	checkZoom(320, 240, 77, 59, ImageRGBA::INDEX8);
}

static void test_same_size_and_mixed(void)
{
	checkZoom(64, 64, 64, 64, ImageRGBA::RGBA8888);
	checkZoom(64, 300, 200, 30, ImageRGBA::RGBA8888);
}

/* OperateImp: the doubling/quartering steps go through QuadPointZoom too. */
static void checkOperate(unsigned sw, unsigned sh, unsigned dw, unsigned dh)
{
	ImageRGBA *src = randomImage(sw, sh, ImageRGBA::RGBA8888, sw + sh);
	ImageRGBA *clone = src->CreateClone();
	ImageRGBA ref(1, 1, 255, ImageRGBA::RGBA8888);
	ImageRGBA got(1, 1, 255, ImageRGBA::RGBA8888);
	EiclSize sz(dw, dh);
	unsigned cw = sw, ch = sh;

	/* the steps of OperateImp, with the reference zoom */
	if (sw < dw && sh < dh) {
		while (clone->Width() * 2 < dw && clone->Height() * 2 < dh) {
			cw *= 2;
			ch *= 2;
			refZoom(clone, &ref, cw, ch);
			clone->Duplicate(&ref);
		}
	} else if (sw > dw && sh > dh) {
		while (clone->Width() / 4 > dw && clone->Height() / 4 > dh) {
			cw /= 4;
			ch /= 4;
			refZoom(clone, &ref, cw, ch);
			clone->Duplicate(&ref);
		}
	}
	refZoom(clone, &ref, dw, dh);
	TEST_ASSERT_EQUAL_INT(0, ImgOpQuadPointZoom::OperateImp(src, &got, &sz));
	TEST_ASSERT_EQUAL_UINT(dw, got.Width());
	TEST_ASSERT_EQUAL_UINT(dh, got.Height());
	TEST_ASSERT_EQUAL_MEMORY(ref.GetImageBufferPtr(), got.GetImageBufferPtr(), dw * dh * 4);
	delete clone;
	delete src;
}

static void test_operate(void)
{
	checkOperate(20, 15, 640, 448);
	checkOperate(1280, 960, 64, 48);
	checkOperate(100, 100, 150, 150);
}

static long msSince(const struct timeval *t0)
{
	struct timeval t;

	gettimeofday(&t, 0);
	return (t.tv_sec - t0->tv_sec) * 1000 + (t.tv_usec - t0->tv_usec) / 1000;
}

/* Not a check: the time of a 320x224 -> 640x448 zoom, old and new. */
static void test_report_time(void)
{
	ImageRGBA *src = randomImage(320, 224, ImageRGBA::RGBA8888, 1);
	ImageRGBA dst(1, 1, 255, ImageRGBA::RGBA8888);
	EiclSize sz(640, 448);
	struct timeval t0;
	long oldMs, newMs;

	gettimeofday(&t0, 0);
	refZoom(src, &dst, 640, 448);
	oldMs = msSince(&t0);
	gettimeofday(&t0, 0);
	ImgOpQuadPointZoom::QuadPointZoom(src, &dst, &sz);
	newMs = msSince(&t0);
	printf("zoom 320x224 -> 640x448: double %ld ms, fixed point %ld ms\n", oldMs, newMs);
	delete src;
}

void setUp(void)
{}

void tearDown(void)
{}

extern "C" int __wrap_main(int, char **)
{
	startTests();
	UNITY_BEGIN();
	RUN_TEST(test_enlarge_rgba);
	RUN_TEST(test_reduce_rgba);
	RUN_TEST(test_indexed);
	RUN_TEST(test_same_size_and_mixed);
	RUN_TEST(test_operate);
	RUN_TEST(test_report_time);
	return UNITY_END();
}
