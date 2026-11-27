/*
 * Texts that modules without translatable resources of their own show (the
 * music player), read at startup from the strings.txt of the language pack,
 * so that a language pack translates them without a different module.
 */

#include <stdio.h>
#include <string.h>
#include "uistrings.h"

char bnMusicStrings[MUSIC_STRING_COUNT][MUSIC_STRING_SIZE] = {
	"Album",
	"Track",
	"Unknown",
	"Favorite",
	"Track",
	"Unknown",
};

/* The slots each key of strings.txt fills: a key can fill several. */
static const struct {
	const char *key;
	char *slot;
} s_keys[] = {
	{ "music_album", bnMusicStrings[MUSIC_ALBUM] },
	{ "music_track", bnMusicStrings[MUSIC_TRACK] },
	{ "music_track", bnMusicStrings[MUSIC_TRACK_SJIS] },
	{ "music_unknown", bnMusicStrings[MUSIC_UNKNOWN] },
	{ "music_unknown", bnMusicStrings[MUSIC_UNKNOWN_SJIS] },
	{ "music_favorite", bnMusicStrings[MUSIC_FAVORITE] },
};

#define KEY_COUNT (sizeof(s_keys) / sizeof(s_keys[0]))

/* Copies value into slot, cut to MUSIC_STRING_SIZE - 1 bytes, never in the
   middle of a UTF-8 character. */
static void set_slot(char *slot, const char *value)
{
	size_t len = strlen(value);

	if (len > MUSIC_STRING_SIZE - 1) {
		len = MUSIC_STRING_SIZE - 1;
		while (len > 0 && ((unsigned char)value[len] & 0xc0) == 0x80)
			len--;
	}
	memcpy(slot, value, len);
	slot[len] = 0;
}

void LoadUiStrings(const char *path)
{
	char line[512];
	FILE *fp;
	int whole = 1;

	fp = fopen(path, "r");
	if (fp == 0)
		return;
	while (fgets(line, sizeof(line), fp) != 0) {
		size_t len = strlen(line);
		int start = whole;
		char *value;
		unsigned i;

		/* The rest of a line longer than the buffer is not a line of its own. */
		whole = len > 0 && line[len - 1] == '\n';
		if (!start)
			continue;
		while (len > 0 && (line[len - 1] == '\n' || line[len - 1] == '\r'))
			line[--len] = 0;
		value = strchr(line, '=');
		if (value == 0)
			continue;
		*value++ = 0;
		for (i = 0; i < KEY_COUNT; i++)
			if (strcmp(line, s_keys[i].key) == 0)
				set_slot(s_keys[i].slot, value);
	}
	fclose(fp);
}
