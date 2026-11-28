/*
 * The modules of the pages (thXmlLoader, src/script/thxmlloader.cpp): a module
 * a page names as ".amx", or any module whose content is a plain AMX program,
 * is loaded as it is from anywhere; it is trusted (private natives) only from
 * /opt0/bn/script/ or /channels/ for a local page, and any other makes the
 * page untrusted (run as a network page). Any other module is decrypted as
 * before.
 *
 * The tests need the encrypted module parts/focus.bnx of the Definitive Patch:
 * the loader decrypts it, and the program it gives is the plain module of the
 * other tests. They write their pages in the current directory and their
 * modules in /opt0/bn/script/ and /channels/ (when it exists) under names
 * starting with ".amx_loader_test", removed at the end.
 */

#include <stdio.h>
#include <string.h>
#include <unistd.h>
#include <string>
#include "unity.h"
#include "script/thxmlloader.h"
#include "xml/xmlparse_ns.h"
#include "support/testutil.h"

#define SCRIPT_DIR "/opt0/bn/script/"
#define PLAIN SCRIPT_DIR ".amx_loader_test.amx"
#define PLAIN_BNX SCRIPT_DIR ".amx_loader_test.bnx"
#define BAD SCRIPT_DIR ".amx_loader_test_bad.amx"
#define LINK SCRIPT_DIR ".amx_loader_test_link.amx"
#define CHANNELS_DIR "/channels/"
#define CHANNEL_PLAIN CHANNELS_DIR ".amx_loader_test.amx"
#define CHANNEL_BNX CHANNELS_DIR ".amx_loader_test.bnx"
#define CHANNEL_LINK CHANNELS_DIR ".amx_loader_test_link.amx"
#define PAGE "amx_loader_test.xml"
#define OUTSIDE "amx_loader_test_outside.amx"
#define OUTSIDE_BNX "amx_loader_test_outside.bnx"

/* Results of thXmlLoader: the page and its modules loaded (trusted or not), a
   module refused as a plain program, a module that does not decrypt, a missing
   module. */
#define LOADED 200
#define UNTRUSTED 1200 /* loaded, but the page runs as a network page */
#define REFUSED (int)0xfffea067
#define NOT_DECRYPTED (int)0xfffea06d
#define MISSING 404

static string s_program; /* parts/focus, decrypted */
static string s_localKey;   /* message key of a trusted local page */
static string s_lastKey;    /* message key of the last page loaded */

static string cwd()
{
	char buf[512];

	return getcwd(buf, sizeof(buf)) != 0 ? buf : "";
}

static void writeFile(const char *path, const string &data)
{
	FILE *fp = fopen(path, "wb");

	TEST_ASSERT_NOT_NULL(fp);
	TEST_ASSERT_EQUAL_INT(data.size(), fwrite(data.data(), 1, data.size(), fp));
	fclose(fp);
}

/* The size an AMX header gives, -1 for a buffer that does not start with one. */
static int amxSize(const unsigned char *p, int len)
{
	if (len < 8 || p[4] != 0xe0 || p[5] != 0xf1)
		return -1;
	return p[0] | p[1] << 8 | p[2] << 16 | p[3] << 24;
}

/*
 * Loads a page of the current directory whose only module is src, as bn
 * loads a page; returns the result of the loader (UNTRUSTED for a page loaded
 * untrusted), and the program of the module in image when it is loaded.
 */
static int loadPage(const char *src, string *image = 0)
{
	FILE *fp = fopen(PAGE, "wb");

	TEST_ASSERT_NOT_NULL(fp);
	fprintf(fp,
	    "<?xml version=\"1.0\"?>\n"
	    "<RESOURCE version=\"1.1\" xmlns=\"http://www.scei.co.jp/bn/2002/\" screen_w=\"640\" "
	    "screen_h=\"480\" >\n"
	    "\t<SCRIPT id=\"main\" src=\"%s\" type=\"binary/small\"/>\n"
	    "</RESOURCE>\n",
	    src);
	fclose(fp);

	thXmlLoader *loader =
	    new thXmlLoader("file:" + cwd() + "/" PAGE, "", "", SceneWindow::MODE_FG, THXML_NO_HISTORY, 0, 0, Buffer());
	loader->threadProc();
	int rc = loader->m_resultCode;
	s_lastKey = loader->m_key;
	if (rc == LOADED && loader->m_untrusted)
		rc = UNTRUSTED;
	if (image != 0 && (rc == LOADED || rc == UNTRUSTED)) {
		const unsigned char *p = (const unsigned char *)(void *)loader->m_imageMap["main"];
		int size = amxSize(p, 8);

		TEST_ASSERT_TRUE(size > 0);
		*image = string((const char *)p, size);
	}
	delete loader;
	return rc;
}

/* The tests after the first need the program it decrypts. */
static void needProgram(void)
{
	if (s_program.size() == 0)
		TEST_IGNORE_MESSAGE("parts/focus was not decrypted");
}

static int trusted(const char *pageUri, const string &img)
{
	return trustedPlainAmx(pageUri, PLAIN, img.data(), img.size());
}

static void removeFiles()
{
	unlink(PLAIN);
	unlink(PLAIN_BNX);
	unlink(BAD);
	unlink(LINK);
	unlink(PAGE);
	unlink(OUTSIDE);
	unlink(OUTSIDE_BNX);
	unlink(CHANNEL_PLAIN);
	unlink(CHANNEL_BNX);
	unlink(CHANNEL_LINK);
}

void setUp(void)
{}

void tearDown(void)
{
	unlink(BAD);
	unlink(LINK);
	unlink(PLAIN_BNX);
	unlink(PAGE);
	unlink(OUTSIDE);
	unlink(OUTSIDE_BNX);
}

/* Runs first: the decrypted program is the plain module of the tests after it. */
static void test_encrypted_module_is_decrypted(void)
{
	TEST_ASSERT_EQUAL_INT(LOADED, loadPage("file:/opt0/bn/script/parts/focus", &s_program));
	TEST_ASSERT_EQUAL_INT(s_program.size(), amxSize((const unsigned char *)s_program.data(), s_program.size()));
	TEST_ASSERT_EQUAL_INT(6, s_program[6]);
	writeFile(PLAIN, s_program);
}

static void test_plain_module_is_loaded_as_it_is(void)
{
	string image;

	needProgram();
	TEST_ASSERT_EQUAL_INT(LOADED, loadPage("file:" PLAIN, &image));
	TEST_ASSERT_TRUE(image == s_program);
	s_localKey = s_lastKey;
}

/* Sony's pages link each other as "file://opt0/...". */
static void test_plain_module_path_is_resolved(void)
{
	needProgram();
	TEST_ASSERT_EQUAL_INT(LOADED, loadPage("file://opt0/bn/script/.amx_loader_test.amx"));
	TEST_ASSERT_EQUAL_INT(LOADED, loadPage("file:/opt0/bn/script/parts/../.amx_loader_test.amx"));
}

/* Loaded, but the page runs as a network page, with the network message key. */
static void test_plain_module_outside_the_scripts_is_untrusted(void)
{
	string image;

	needProgram();
	writeFile(OUTSIDE, s_program);
	TEST_ASSERT_EQUAL_INT(UNTRUSTED, loadPage(OUTSIDE, &image));
	TEST_ASSERT_TRUE(image == s_program);
	TEST_ASSERT_TRUE(s_lastKey != s_localKey);
	TEST_ASSERT_EQUAL_INT(UNTRUSTED, loadPage(("file:/opt0/bn/script/../../.." + cwd() + "/" OUTSIDE).c_str()));
}

static void test_link_out_of_the_scripts_is_untrusted(void)
{
	needProgram();
	writeFile(OUTSIDE, s_program);
	TEST_ASSERT_EQUAL_INT(0, symlink((cwd() + "/" OUTSIDE).c_str(), LINK));
	TEST_ASSERT_EQUAL_INT(UNTRUSTED, loadPage("file:" LINK));
}

/* The extension decides: a plain program named .bnx is decrypted, and fails. */
static void test_plain_program_named_bnx_is_loaded(void)
{
	string image;

	needProgram();
	writeFile(PLAIN_BNX, s_program);
	TEST_ASSERT_EQUAL_INT(LOADED, loadPage("file:/opt0/bn/script/.amx_loader_test", &image));
	TEST_ASSERT_TRUE(image == s_program);
	TEST_ASSERT_EQUAL_INT(LOADED, loadPage("file:" PLAIN_BNX));
}

static void test_plain_program_named_bnx_outside_the_scripts_is_untrusted(void)
{
	needProgram();
	writeFile(OUTSIDE_BNX, s_program);
	TEST_ASSERT_EQUAL_INT(UNTRUSTED, loadPage(OUTSIDE_BNX));
	TEST_ASSERT_EQUAL_INT(UNTRUSTED, loadPage("amx_loader_test_outside"));
}

/* The local copies of the network channels, with their modules decrypted. */
static void test_plain_module_in_the_channels_is_loaded(void)
{
	string image;

	needProgram();
	if (access(CHANNELS_DIR, W_OK) != 0)
		TEST_IGNORE_MESSAGE(CHANNELS_DIR " is missing");
	writeFile(CHANNEL_BNX, s_program);
	TEST_ASSERT_EQUAL_INT(LOADED, loadPage("file:/channels/.amx_loader_test", &image));
	TEST_ASSERT_TRUE(image == s_program);
	writeFile(CHANNEL_PLAIN, s_program);
	TEST_ASSERT_EQUAL_INT(LOADED, loadPage("file://channels/.amx_loader_test.amx"));
	TEST_ASSERT_TRUE(trustedPlainAmx("file:/channels/x/main.xml", CHANNEL_BNX, s_program.data(), s_program.size()));
	TEST_ASSERT_FALSE(trustedPlainAmx("file:/mnt/cdrom/main.xml", CHANNEL_BNX, s_program.data(), s_program.size()));
	writeFile(OUTSIDE, s_program);
	TEST_ASSERT_EQUAL_INT(0, symlink((cwd() + "/" OUTSIDE).c_str(), CHANNEL_LINK));
	TEST_ASSERT_EQUAL_INT(UNTRUSTED, loadPage("file:" CHANNEL_LINK));
	unlink(CHANNEL_PLAIN);
	unlink(CHANNEL_BNX);
	unlink(CHANNEL_LINK);
}

static void test_encrypted_module_named_amx_is_refused(void)
{
	string bnx = readFile(SCRIPT_DIR "parts/focus.bnx");

	TEST_ASSERT_TRUE(bnx.size() > 0);
	writeFile(BAD, bnx);
	TEST_ASSERT_FALSE(trustedPlainAmx("/bntmp/test/page.xml", BAD, bnx.data(), bnx.size()));
	TEST_ASSERT_EQUAL_INT(REFUSED, loadPage("file:" BAD));
}

static void test_missing_plain_module(void)
{
	TEST_ASSERT_EQUAL_INT(MISSING, loadPage("file:/opt0/bn/script/.amx_loader_test_missing.amx"));
}

/* Trusted only for a page that would decrypt its modules with the local key. */
static void test_page_origin(void)
{
	needProgram();
	TEST_ASSERT_TRUE(trusted("file:/opt0/bn/script/game/game.xml", s_program));
	TEST_ASSERT_TRUE(trusted("file://opt0/bn/script/music/music.xml", s_program));
	TEST_ASSERT_TRUE(trusted("/bntmp/test/page.xml", s_program));
	TEST_ASSERT_TRUE(trusted("file:/mnt/usb/page.xml", s_program));
	TEST_ASSERT_FALSE(trusted("file:/mnt/cdrom/page.xml", s_program));
	TEST_ASSERT_FALSE(trusted("/mnt/cdrom/page.xml", s_program));
	TEST_ASSERT_FALSE(trusted("http://example.com/page.xml", s_program));
	TEST_ASSERT_FALSE(trusted("https://example.com/page.xml", s_program));
	TEST_ASSERT_FALSE(
	    trustedPlainAmx("http://example.com/page.xml", "/bntmp/cache/0001", s_program.data(), s_program.size()));
	TEST_ASSERT_FALSE(
	    trustedPlainAmx("file:/mnt/usb/page.xml", "/mnt/usb/main.amx", s_program.data(), s_program.size()));
}

/* Sets the 32-bit field at offset of an AMX header. */
static void setField(string &img, int offset, int value)
{
	for (int i = 0; i < 4; i++)
		img[offset + i] = (char)(value >> (8 * i));
}

/* A whole program: the signature, file version 6, the size of the file in its
   header, and blocks in order within its memory (cod, dat, hea and stp at 12,
   16, 20 and 24). */
static void test_header(void)
{
	string img;

	needProgram();
	img = s_program;
	img[4] = 0xe1;
	TEST_ASSERT_FALSE(trusted("/bntmp/test/page.xml", img));
	img = s_program;
	img[6] = 7;
	TEST_ASSERT_FALSE(trusted("/bntmp/test/page.xml", img));
	img = s_program + '\0';
	TEST_ASSERT_FALSE(trusted("/bntmp/test/page.xml", img));
	img = s_program.substr(0, s_program.size() - 1);
	TEST_ASSERT_FALSE(trusted("/bntmp/test/page.xml", img));
	img = s_program.substr(0, 40);
	TEST_ASSERT_FALSE(trusted("/bntmp/test/page.xml", img));
	img = s_program;
	setField(img, 24, s_program.size() - 1); /* stp: less memory than the file */
	TEST_ASSERT_FALSE(trusted("/bntmp/test/page.xml", img));
	img = s_program;
	setField(img, 20, 0x7fffffff); /* hea past stp */
	TEST_ASSERT_FALSE(trusted("/bntmp/test/page.xml", img));
	img = s_program;
	setField(img, 12, 8); /* cod inside the header */
	TEST_ASSERT_FALSE(trusted("/bntmp/test/page.xml", img));
	TEST_ASSERT_TRUE(trusted("/bntmp/test/page.xml", s_program));
}

extern "C" int __wrap_main(int, char **)
{
	startTests();
	XmlParse::Init();
	removeFiles();
	UNITY_BEGIN();
	RUN_TEST(test_encrypted_module_is_decrypted);
	RUN_TEST(test_plain_module_is_loaded_as_it_is);
	RUN_TEST(test_plain_module_path_is_resolved);
	RUN_TEST(test_plain_module_outside_the_scripts_is_untrusted);
	RUN_TEST(test_link_out_of_the_scripts_is_untrusted);
	RUN_TEST(test_plain_program_named_bnx_is_loaded);
	RUN_TEST(test_plain_program_named_bnx_outside_the_scripts_is_untrusted);
	RUN_TEST(test_plain_module_in_the_channels_is_loaded);
	RUN_TEST(test_encrypted_module_named_amx_is_refused);
	RUN_TEST(test_missing_plain_module);
	RUN_TEST(test_page_origin);
	RUN_TEST(test_header);
	int failures = UNITY_END();
	removeFiles();
	return failures;
}
