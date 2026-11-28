/*
 * ImgOpQuadPointZoom: bilinear (four-sample) scaling of an ImageRGBA.
 * OperateImp doubles or quarters a clone of the source until it is near the
 * target, then does the final step to the exact size. Fixed point only (no
 * soft-float double per pixel); the result is bit for bit that of the
 * original double version (tests/imgzoom_test.cpp).
 */

#include "imagergba.h"
#include "eiclsize.h"

#include <stdlib.h>

#include "imgopquadpointzoom.h"

int ImgOpQuadPointZoom::OperateImp(ImageRGBA *src, ImageRGBA *dst, const void *param)
{
	const EiclSize *req = (const EiclSize *)param;
	EiclSize sz(req->w, req->h);
	int result;
	ImageRGBA *clone = src->CreateClone();

	if (clone) {
		EiclSize cur;

		cur.w = src->Width();
		cur.h = src->Height();
		result = 0;
		if (clone->Width() < (unsigned)sz.GetWidth() && clone->Height() < (unsigned)sz.GetHeight()) {
			while (!result && clone->Width() * 2 < (unsigned)sz.GetWidth()
			    && clone->Height() * 2 < (unsigned)sz.GetHeight()) {
				cur.w *= 2;
				cur.h *= 2;
				result = QuadPointZoom(clone, dst, &cur);
				if (!result)
					clone->Duplicate(dst);
			}
		} else if (clone->Width() > (unsigned)sz.GetWidth() && clone->Height() > (unsigned)sz.GetHeight()) {
			while (!result && clone->Width() / 4 > (unsigned)sz.GetWidth()
			    && clone->Height() / 4 > (unsigned)sz.GetHeight()) {
				cur.w /= 4;
				cur.h /= 4;
				result = QuadPointZoom(clone, dst, &cur);
				if (!result)
					clone->Duplicate(dst);
			}
		}
		if (!result)
			result = QuadPointZoom(clone, dst, param);
		delete clone;
	} else {
		result = 16;
	}
	return result;
}

/* The four samples of a destination pixel: rows y0 and y0+1, columns x0 and
   x0+1 of the source (clamped to its last row and column), weighted by the
   sixteenths of the source position, fx and fy:
   (16-fx)(16-fy), fx(16-fy), (16-fx)fy, fx*fy. Each product is shifted right
   by 8 on its own, as in the original. Integer arithmetic only: the position
   x*srcW/dstW in sixteenths, floor(16*x*srcW/dstW), is the same as the old
   (int)(double(x*srcW)/dstW*16.0), because a double quotient of numbers
   below 2^32 is never within 1/dstW of the next sixteenth. */
static inline const unsigned char *src_pixel(const unsigned char *row, const unsigned char *clut, unsigned x)
{
	return clut ? clut + row[x] : row + 4 * x; /* clut + index: as ImageRGBA::GetPixel */
}

int ImgOpQuadPointZoom::QuadPointZoom(ImageRGBA *src, ImageRGBA *dst, const void *param)
{
	const EiclSize *req = (const EiclSize *)param;
	EiclSize sz(req->w, req->h);
	unsigned srcW, srcH, dstW, dstH;
	unsigned x, y, i;
	unsigned *colX;
	unsigned char *colF;
	const unsigned char *image;
	const unsigned char *clut;
	unsigned char *out;
	unsigned bpp;

	dst->Reconstruct(sz.GetWidth(), sz.GetHeight(), 255, ImageRGBA::RGBA8888);

	srcW = src->Width();
	srcH = src->Height();
	dstW = dst->Width();
	dstH = dst->Height();
	if (dstW == 0 || dstH == 0)
		return 0;

	colX = (unsigned *)malloc(dstW * sizeof(unsigned));
	colF = (unsigned char *)malloc(dstW);
	if (colX == 0 || colF == 0) {
		free(colX);
		free(colF);
		return 16;
	}
	/* column of each destination pixel and its sixteenths */
	for (x = 0; x < dstW; x++) {
		unsigned a = x * srcW;

		colX[x] = a / dstW;
		colF[x] = (unsigned char)((a % dstW) * 16 / dstW);
	}

	image = (const unsigned char *)src->GetImageBufferPtr();
	clut = src->IsClut() ? (const unsigned char *)src->GetClutBufferPtr() : 0;
	bpp = clut ? 1 : 4;
	out = (unsigned char *)dst->GetImageBufferPtr();

	for (y = 0; y < dstH; y++) {
		unsigned a = y * srcH;
		unsigned y0 = a / dstH;
		unsigned fy = (a % dstH) * 16 / dstH;
		unsigned y1 = y0 + 1 < srcH ? y0 + 1 : srcH - 1;
		const unsigned char *row0 = image + bpp * srcW * (y0 < srcH ? y0 : srcH - 1);
		const unsigned char *row1 = image + bpp * srcW * y1;

		for (x = 0; x < dstW; x++, out += 4) {
			unsigned x0 = colX[x];
			unsigned fx = colF[x];
			unsigned xa = x0 < srcW ? x0 : srcW - 1;
			unsigned xb = x0 + 1 < srcW ? x0 + 1 : srcW - 1;
			const unsigned char *p00 = src_pixel(row0, clut, xa);
			const unsigned char *p01 = src_pixel(row0, clut, xb);
			const unsigned char *p10 = src_pixel(row1, clut, xa);
			const unsigned char *p11 = src_pixel(row1, clut, xb);
			unsigned w00 = (16 - fx) * (16 - fy);
			unsigned w01 = fx * (16 - fy);
			unsigned w10 = (16 - fx) * fy;
			unsigned w11 = fx * fy;

			for (i = 0; i < 4; i++)
				out[i] = (unsigned char)(((p00[i] * w00) >> 8) + ((p01[i] * w01) >> 8)
				    + ((p10[i] * w10) >> 8) + ((p11[i] * w11) >> 8));
		}
	}
	free(colX);
	free(colF);
	return 0;
}
