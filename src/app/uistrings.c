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

/* The keys of strings.txt and the slots they fill. The _SJIS slots take the
   Shift-JIS bytes of their _sjis key (the Japanese pack) as they are; without
   that key they take the text of the plain key (fallback). */
static const struct {
	const char *key;
	int slot;
	int fallback; /* second slot of the plain key, or -1 */
	int sjis;     /* the value is Shift-JIS, not UTF-8 */
} s_keys[] = {
	{ "music_album", MUSIC_ALBUM, -1, 0 },
	{ "music_track", MUSIC_TRACK, MUSIC_TRACK_SJIS, 0 },
	{ "music_unknown", MUSIC_UNKNOWN, MUSIC_UNKNOWN_SJIS, 0 },
	{ "music_favorite", MUSIC_FAVORITE, -1, 0 },
	{ "music_track_sjis", MUSIC_TRACK_SJIS, -1, 1 },
	{ "music_unknown_sjis", MUSIC_UNKNOWN_SJIS, -1, 1 },
};

#define KEY_COUNT (sizeof(s_keys) / sizeof(s_keys[0]))

/* Length of value cut to MUSIC_STRING_SIZE - 1 bytes, never in the middle of
   a UTF-8 character. */
static size_t cut_utf8(const char *value)
{
	size_t len = strlen(value);

	if (len > MUSIC_STRING_SIZE - 1) {
		len = MUSIC_STRING_SIZE - 1;
		while (len > 0 && ((unsigned char)value[len] & 0xc0) == 0x80)
			len--;
	}
	return len;
}

/* Length of value cut to MUSIC_STRING_SIZE - 1 bytes, never between the two
   bytes of a Shift-JIS character (lead byte 0x81..0x9f or 0xe0..0xfc). */
static size_t cut_sjis(const char *value)
{
	size_t len = 0;

	while (value[len] != 0) {
		unsigned char c = value[len];
		size_t n = (c >= 0x81 && c <= 0x9f) || (c >= 0xe0 && c <= 0xfc) ? 2 : 1;

		if (len + n > MUSIC_STRING_SIZE - 1 || (n == 2 && value[len + 1] == 0))
			break;
		len += n;
	}
	return len;
}

static void set_slot(int slot, const char *value, size_t len)
{
	memcpy(bnMusicStrings[slot], value, len);
	bnMusicStrings[slot][len] = 0;
}

void LoadUiStrings(const char *path)
{
	char line[512];
	FILE *fp;
	int whole = 1;
	int own[MUSIC_STRING_COUNT] = { 0 }; /* slots set by an _sjis key */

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
		for (i = 0; i < KEY_COUNT; i++) {
			if (strcmp(line, s_keys[i].key) != 0)
				continue;
			if (s_keys[i].sjis) {
				set_slot(s_keys[i].slot, value, cut_sjis(value));
				own[s_keys[i].slot] = 1;
				continue;
			}
			set_slot(s_keys[i].slot, value, cut_utf8(value));
			if (s_keys[i].fallback >= 0 && !own[s_keys[i].fallback])
				set_slot(s_keys[i].fallback, value, cut_utf8(value));
		}
	}
	fclose(fp);
}
