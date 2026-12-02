#ifndef APP_THEME_H
#define APP_THEME_H

/*
 * Color themes of the menus (not in Sony's bn): the stock blue of the scripts is replaced by the colors of the
 * theme when an object gets its color (SetColor, AnimColor), and the crystal textures are recolored when they are
 * loaded. Theme 0 (THEME_CLASSIC) changes nothing.
 */
enum {
	THEME_CLASSIC = 0, /* the stock blue */
	THEME_VIOLET = 1, /* Midnight Violet */
	THEME_AMBER = 2,
	THEME_GREEN = 3,
	THEME_RED = 4,
	THEME_COUNT = 5
};

int theme_get();
/* Out of range is THEME_CLASSIC. */
void theme_set(int theme);
/* Replaces a stock color of the scripts with that of the theme; any other color is left alone. */
void theme_map_color(float &r, float &g, float &b);
/* Recolors the 32-bit pixels and 32-bit palettes of a TIM2 file in memory for the theme. */
void theme_tint_tim2(void *data, unsigned int size);

#endif
