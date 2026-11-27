/*
 * The texts of the music player (bnMusicStrings, src/app/uistrings.c) read
 * from a strings.txt.
 */

#include <stdio.h>
#include <string.h>
#include <unistd.h>
#include "unity.h"
#include "app/uistrings.h"
#include "support/testutil.h"

#define TXT "uistrings_test.txt"

static void writeTxt(const char *body)
{
	FILE *fp = fopen(TXT, "wb");

	TEST_ASSERT_NOT_NULL(fp);
	fputs(body, fp);
	fclose(fp);
}

void setUp(void)
{}

void tearDown(void)
{
	unlink(TXT);
}

/* Runs first: the texts are kept from one test to the next. */
static void test_missing_file_keeps_built_in_texts(void)
{
	LoadUiStrings("uistrings_test_missing.txt");
	TEST_ASSERT_EQUAL_STRING("Album", bnMusicStrings[MUSIC_ALBUM]);
	TEST_ASSERT_EQUAL_STRING("Track", bnMusicStrings[MUSIC_TRACK]);
	TEST_ASSERT_EQUAL_STRING("Unknown", bnMusicStrings[MUSIC_UNKNOWN]);
	TEST_ASSERT_EQUAL_STRING("Favorite", bnMusicStrings[MUSIC_FAVORITE]);
	TEST_ASSERT_EQUAL_STRING("Track", bnMusicStrings[MUSIC_TRACK_SJIS]);
	TEST_ASSERT_EQUAL_STRING("Unknown", bnMusicStrings[MUSIC_UNKNOWN_SJIS]);
}

/* Comments, unknown keys and CR LF line ends; track and unknown fill two
   slots each. */
static void test_texts_from_file(void)
{
	writeTxt("# Translatable strings\r\n"
	         "skb_delete=Удалить\r\n"
	         "music_album=Альбом\r\n"
	         "music_track=Трек\r\n"
	         "music_unknown=Неизвестно\n"
	         "music_favorite=Избранное");
	LoadUiStrings(TXT);
	TEST_ASSERT_EQUAL_STRING("Альбом", bnMusicStrings[MUSIC_ALBUM]);
	TEST_ASSERT_EQUAL_STRING("Трек", bnMusicStrings[MUSIC_TRACK]);
	TEST_ASSERT_EQUAL_STRING("Неизвестно", bnMusicStrings[MUSIC_UNKNOWN]);
	TEST_ASSERT_EQUAL_STRING("Избранное", bnMusicStrings[MUSIC_FAVORITE]);
	TEST_ASSERT_EQUAL_STRING("Трек", bnMusicStrings[MUSIC_TRACK_SJIS]);
	TEST_ASSERT_EQUAL_STRING("Неизвестно", bnMusicStrings[MUSIC_UNKNOWN_SJIS]);
}

static void test_missing_key_keeps_text(void)
{
	writeTxt("music_album=Album\n");
	LoadUiStrings(TXT);
	TEST_ASSERT_EQUAL_STRING("Album", bnMusicStrings[MUSIC_ALBUM]);
	TEST_ASSERT_EQUAL_STRING("Трек", bnMusicStrings[MUSIC_TRACK]);
}

/* At most 63 bytes, and a character cut by the 63rd byte is dropped whole. */
static void test_long_text_cut(void)
{
	writeTxt("music_album=0123456789012345678901234567890123456789012345678901234567890123456789\n"
	         "music_track=АБВГДЕЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮЯ\n");
	LoadUiStrings(TXT);
	TEST_ASSERT_EQUAL_STRING("012345678901234567890123456789012345678901234567890123456789012",
	    bnMusicStrings[MUSIC_ALBUM]);
	TEST_ASSERT_EQUAL_STRING("АБВГДЕЖЗИЙКЛМНОПРСТУФХЦЧШЩЪЫЬЭЮ", bnMusicStrings[MUSIC_TRACK]);
}

/* The rest of a line longer than the read buffer (511 bytes and the NUL) is
   not read as a line of its own. */
static void test_long_line_tail_ignored(void)
{
	char body[1200];

	strcpy(body, "music_favorite=");
	memset(body + strlen(body), 'x', 496);
	strcpy(body + 511, "music_unknown=Tail\nmusic_album=Next\n");
	writeTxt(body);
	LoadUiStrings(TXT);
	TEST_ASSERT_EQUAL_STRING("Неизвестно", bnMusicStrings[MUSIC_UNKNOWN]);
	TEST_ASSERT_EQUAL_STRING("Next", bnMusicStrings[MUSIC_ALBUM]);
	TEST_ASSERT_EQUAL(MUSIC_STRING_SIZE - 1, strlen(bnMusicStrings[MUSIC_FAVORITE]));
}

extern "C" int __wrap_main(int, char **)
{
	startTests();
	UNITY_BEGIN();
	RUN_TEST(test_missing_file_keeps_built_in_texts);
	RUN_TEST(test_texts_from_file);
	RUN_TEST(test_missing_key_keeps_text);
	RUN_TEST(test_long_text_cut);
	RUN_TEST(test_long_line_tail_ignored);
	return UNITY_END();
}
