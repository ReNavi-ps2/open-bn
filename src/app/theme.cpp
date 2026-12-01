/*
 * Color themes of the menus (not in Sony's bn, idea and colors from psbbn-Nexus "Customize"). The theme is chosen
 * in the system settings (Screen group) and kept in /opt0/bn/sysconf/theme (syscnf.cpp).
 *
 * Text and bars: the scripts set the stock colors as literals (about 230 SetColor/AnimColor calls), so SetColor and
 * AnimColor pass every color through theme_map_color, which replaces only those exact values.
 * Crystals: their four TIM2 textures are recolored when loaded (imgDecStart with IMG_THEME_TINT), keeping the
 * brightness and the alpha of each pixel and moving its hue toward the tint of the theme.
 */

#include "app/theme.h"
#include "gfx/tim2.h"

/* The colors of a theme (RGB 0..1). */
struct ThemeColors {
	float tint[3];  /* crystals and the other blue of the scripts (formula of tint_float) */
	float active[3];  /* text and bars of the stock light blue */
	float inactive[3];  /* text of a disabled item of the main menu, stock dark blue */
};

/* clang-format off */
static const ThemeColors s_themes[THEME_COUNT] = {
	{ { 0.0f, 0.0f, 0.0f }, { 0.0f, 0.0f, 0.0f }, { 0.0f, 0.0f, 0.0f } },  /* Classic Blue: never used */
	{ { 0.63f, 0.11f, 1.0f }, { 0.77f, 0.53f, 1.0f }, { 0.27f, 0.14f, 0.43f } },  /* Midnight Violet */
	{ { 1.0f, 0.56f, 0.08f }, { 1.0f, 0.64f, 0.16f }, { 0.42f, 0.24f, 0.055f } },  /* Amber */
	{ { 0.15f, 1.0f, 0.38f }, { 0.32f, 1.0f, 0.55f }, { 0.07f, 0.38f, 0.17f } },  /* Green */
	{ { 1.0f, 0.12f, 0.18f }, { 1.0f, 0.20f, 0.13f }, { 0.43f, 0.055f, 0.035f } },  /* Red */
};
/* clang-format on */

enum {
	MAP_ACTIVE,
	MAP_INACTIVE,
	MAP_TINT,
	MAP_HEADING
};

/* The stock colors of the scripts (src/bnx) that the themes replace. */
struct StockColor {
	float rgb[3];
	int map;
};

/* clang-format off */
static const StockColor s_stock[] = {
	{ { 0.215f, 0.708f, 0.999f }, MAP_ACTIVE },  /* labels, rows, bars and buttons (~150 calls) */
	{ { 0.2156f, 0.7058f, 1.0f }, MAP_ACTIVE },  /* lines of the guides */
	{ { 0.03f, 0.18f, 0.36f }, MAP_INACTIVE },  /* disabled rows of the main menu */
	{ { 0.0f, 0.54f, 0.78f }, MAP_TINT },  /* buttons of the dialogs (button.inc, msgbox, mailer) */
	{ { 0.0f, 0.2353f, 0.3922f }, MAP_TINT },  /* frame of the windows (parts/window, mailer) */
	{ { 0.902f, 0.902f, 0.215f }, MAP_HEADING },  /* yellow titles of the pages */
	{ { 0.9019f, 0.9019f, 0.2156f }, MAP_HEADING },  /* yellow titles of the guides */
};
/* clang-format on */

static int s_theme = THEME_CLASSIC;

int theme_get()
{
	return s_theme;
}

void theme_set(int theme)
{
	s_theme = theme > THEME_CLASSIC && theme < THEME_COUNT ? theme : THEME_CLASSIC;
}

static inline int close_to(float a, float b)
{
	float d = a - b;
	return d < 0.0005f && d > -0.0005f;
}

/* Hue of the tint, brightness and saturation of rgb: c = peak - spread * (1 - tint[c]), as recolor() of Nexus. */
static void tint_float(float *rgb, const float *tint)
{
	float peak = rgb[0];
	float low = rgb[0];
	for (int i = 1; i < 3; i++) {
		if (rgb[i] > peak)
			peak = rgb[i];
		if (rgb[i] < low)
			low = rgb[i];
	}
	float spread = peak - low;
	for (int i = 0; i < 3; i++)
		rgb[i] = peak - spread * (1.0f - tint[i]);
}

void theme_map_color(float &r, float &g, float &b)
{
	if (s_theme == THEME_CLASSIC)
		return;
	const ThemeColors &t = s_themes[s_theme];
	for (unsigned int i = 0; i < sizeof(s_stock) / sizeof(s_stock[0]); i++) {
		const StockColor &s = s_stock[i];
		if (!close_to(r, s.rgb[0]) || !close_to(g, s.rgb[1]) || !close_to(b, s.rgb[2]))
			continue;
		switch (s.map) {
		case MAP_ACTIVE:
			r = t.active[0], g = t.active[1], b = t.active[2];
			break;
		case MAP_INACTIVE:
			r = t.inactive[0], g = t.inactive[1], b = t.inactive[2];
			break;
		case MAP_TINT: {
			float rgb[3] = { r, g, b };
			tint_float(rgb, t.tint);
			r = rgb[0], g = rgb[1], b = rgb[2];
			break;
		}
		case MAP_HEADING:
			/* yellow would fight with the accent (and is nearly the amber one): a white as bright */
			g = b = r;
			break;
		}
		return;
	}
}

/* The formula of tint_float on n RGBA8888 pixels (PS2 alpha 0..0x80 untouched); tint in 1/256. */
static void tint_rgba32(unsigned char *p, unsigned int n, const int *tint)
{
	for (; n != 0; n--, p += 4) {
		int peak = p[0];
		int low = p[0];
		for (int i = 1; i < 3; i++) {
			if (p[i] > peak)
				peak = p[i];
			if (p[i] < low)
				low = p[i];
		}
		int spread = peak - low;
		if (spread == 0)
			continue;
		for (int i = 0; i < 3; i++)
			p[i] = peak - ((spread * (256 - tint[i]) + 128) >> 8);
	}
}

void theme_tint_tim2(void *data, unsigned int size)
{
	if (s_theme == THEME_CLASSIC || size < sizeof(TIM2_FILE_HEAD))
		return;
	TIM2_FILE_HEAD *file = (TIM2_FILE_HEAD *)data;
	if (file->fileId != TIM2_MAGIC) /* BTM2 is a bitstream */
		return;
	int tint[3];
	for (int i = 0; i < 3; i++)
		tint[i] = (int)(s_themes[s_theme].tint[i] * 256.0f + 0.5f);
	unsigned int off = file->formatId == 1 ? 128 : 16;
	for (int n = 0; n < file->pictures; n++) {
		if (off + sizeof(TIM2_PIC_HEAD) > size)
			return;
		TIM2_PIC_HEAD *pic = (TIM2_PIC_HEAD *)((char *)data + off);
		if (pic->totalSize > size - off || pic->headerSize + pic->imageSize + pic->clutSize > pic->totalSize)
			return;
		unsigned char *image = (unsigned char *)pic + pic->headerSize;
		if (pic->pictFormat == 0 && pic->imageType == TIM2_RGB32)
			tint_rgba32(image, pic->imageSize / 4, tint);
		if ((pic->imageType == TIM2_IDTEX4 || pic->imageType == TIM2_IDTEX8)
		    && (pic->clutType & 0x3f) == TIM2_RGB32)
			tint_rgba32(image + pic->imageSize, pic->clutSize / 4, tint);
		off += pic->totalSize;
	}
}
