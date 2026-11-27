/*
 * Interface strings of the modules, from the strings.txt of the language
 * pack (uistrings.c).
 */

#ifndef UISTRINGS_H
#define UISTRINGS_H

#define UI_STRINGS_PATH "/opt0/bn/strings.txt"

/* Bytes of a string slot, with the NUL. */
#define MUSIC_STRING_SIZE 64

/* The slots of bnMusicStrings. The two _SJIS slots replace the Shift-JIS
   copies of "Track" and "Unknown" that the music player had. */
enum {
	MUSIC_ALBUM,
	MUSIC_TRACK,
	MUSIC_UNKNOWN,
	MUSIC_FAVORITE,
	MUSIC_TRACK_SJIS,
	MUSIC_UNKNOWN_SJIS,
	MUSIC_STRING_COUNT
};

#ifdef __cplusplus
extern "C" {
#endif

/* The texts of the music player module (modules/player.so), which reads the
   slots by their address: the layout of the array is part of its interface. */
extern char bnMusicStrings[MUSIC_STRING_COUNT][MUSIC_STRING_SIZE];

/* Reads the "key=value" lines of the file at path into the slots of the keys
   it knows, each value cut to 63 bytes on a character boundary: UTF-8 for
   the plain keys, Shift-JIS for music_track_sjis and music_unknown_sjis. An
   _SJIS slot without its _sjis key takes the text of the plain key; a slot
   whose keys are missing keeps the text it had. */
void LoadUiStrings(const char *path);

#ifdef __cplusplus
}
#endif

#endif
