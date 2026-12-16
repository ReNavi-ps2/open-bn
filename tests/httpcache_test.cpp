/*
 * The index of the HTTP cache (HttpFile, src/http/httpfile.cpp) in memory, on
 * files in the current directory.
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/stat.h>
#include "unity.h"
#include "http/httpfile.h"
#include "support/testutil.h"

#define ROOT "httpcache_test.d/"
#define DIR_ ROOT "d/"
#define IDX DIR_ "index"

/* name_ is protected in File */
struct TestFile : public HttpFile {
	void setName(const char *n) { name_ = n; }
	string name() { return name_; }
};

static void writeFile(const char *path, const char *body)
{
	FILE *fp = fopen(path, "wb");

	TEST_ASSERT_NOT_NULL(fp);
	fputs(body, fp);
	fclose(fp);
}

static int exists(const char *path)
{
	struct stat st;

	return stat(path, &st) == 0;
}

/* A HttpFile on the test cache directory; LimitCache sets its index path. */
static void openCache(TestFile &hf)
{
	hf.SetClassCacheDir("d/");
	hf.LimitCache(512, 0x1000000);
}

void setUp(void)
{
	HttpFile::cache_path = ROOT;
	File::RmDir("", ROOT, 1);
	mkdir(ROOT, 0755);
	mkdir(DIR_, 0755);
}

void tearDown(void)
{
	File::RmDir("", ROOT, 1);
}

/* add_index appends the line Sony wrote; a lookup finds it with its type and date. */
static void test_add_and_find(void)
{
	TestFile hf;
	char type[32];

	openCache(hf);
	writeFile(DIR_ "0x.xml", "12345");
	hf.setName(DIR_ "0x.xml");
	hf.last_modified = "Thu, 01 Jan 2004";
	TEST_ASSERT_EQUAL(0, hf.add_index("http://h/x.xml", "text/xml; charset=utf-8", 5));
	TEST_ASSERT_EQUAL_STRING("http://h/x.xml " DIR_ "0x.xml text/xml 5 Thu, 01 Jan 2004\n", readFile(IDX).c_str());

	TestFile hf2;
	openCache(hf2);
	TEST_ASSERT_EQUAL(1, hf2.get_localfile_name("http://h/x.xml", type, sizeof(type), 0));
	TEST_ASSERT_EQUAL_STRING(DIR_ "0x.xml", hf2.name().c_str());
	TEST_ASSERT_EQUAL_STRING("text/xml", type);
	TEST_ASSERT_EQUAL_STRING("Thu, 01 Jan 2004", hf2.last_modified.c_str());

	/* the cached file has another size: not used */
	writeFile(DIR_ "0x.xml", "123");
	TEST_ASSERT_EQUAL(0, hf2.get_localfile_name("http://h/x.xml", type, sizeof(type), 0));
}

/* A file written before is read; the first line of a URL wins; no type, no date. */
static void test_reads_file(void)
{
	TestFile hf;
	char type[8] = "x";
	long long size = 0;

	writeFile(IDX, "http://h/a " DIR_ "1a 3\nhttp://h/b " DIR_ "2b image/gif 4\nhttp://h/a " DIR_ "3a 5\n");
	openCache(hf);
	TEST_ASSERT_EQUAL(1, hf.search_uri("http://h/a", type, sizeof(type), &size));
	TEST_ASSERT_EQUAL_STRING(DIR_ "1a", hf.name().c_str());
	TEST_ASSERT_EQUAL(3, (int)size);
	TEST_ASSERT_EQUAL_STRING("", type);
	TEST_ASSERT_EQUAL_STRING("", hf.last_modified.c_str());
	/* a type longer than the buffer is cut */
	char small[4];
	TEST_ASSERT_EQUAL(1, hf.search_uri("http://h/b", small, sizeof(small), &size));
	TEST_ASSERT_EQUAL_STRING("ima", small);
	TEST_ASSERT_EQUAL(0, hf.search_uri("http://h/c", 0, 0, &size));
}

/* Reading stops at a malformed line and drops a last line without a newline. */
static void test_malformed(void)
{
	TestFile hf;
	long long size;

	writeFile(IDX, "http://h/a " DIR_ "1a 3\nbad\nhttp://h/c " DIR_ "2c 3\n");
	openCache(hf);
	TEST_ASSERT_EQUAL(1, hf.search_uri("http://h/a", 0, 0, &size));
	TEST_ASSERT_EQUAL(0, hf.search_uri("http://h/c", 0, 0, &size));

	writeFile(IDX, "http://h/a " DIR_ "1a 3\nhttp://h/c " DIR_ "2c 3");
	TEST_ASSERT_EQUAL(1, hf.search_uri("http://h/a", 0, 0, &size));
	TEST_ASSERT_EQUAL(0, hf.search_uri("http://h/c", 0, 0, &size));
}

/* A hit moves to the top in memory only; LimitCache drops the oldest lines and
   their files and only then rewrites the index, in the new order. */
static void test_sort_and_limit(void)
{
	const char *body = "http://h/a " DIR_ "1a 10\nhttp://h/b " DIR_ "2b 10\nhttp://h/c " DIR_ "3c 10\n";
	TestFile hf;

	writeFile(DIR_ "1a", "a");
	writeFile(DIR_ "2b", "b");
	writeFile(DIR_ "3c", "c");
	writeFile(IDX, body);
	openCache(hf);
	hf.setName(DIR_ "3c");
	TEST_ASSERT_EQUAL(0, hf.sort_index("http://h/c"));
	TEST_ASSERT_EQUAL_STRING(body, readFile(IDX).c_str());

	hf.LimitCache(3, 100);
	TEST_ASSERT_EQUAL_STRING(body, readFile(IDX).c_str());

	hf.LimitCache(2, 100);
	TEST_ASSERT_EQUAL_STRING("http://h/c " DIR_ "3c 10\nhttp://h/a " DIR_ "1a 10\n", readFile(IDX).c_str());
	TEST_ASSERT_TRUE(exists(DIR_ "1a"));
	TEST_ASSERT_FALSE(exists(DIR_ "2b"));
	TEST_ASSERT_TRUE(exists(DIR_ "3c"));

	/* bytes: the second line passes 15 */
	hf.LimitCache(512, 15);
	TEST_ASSERT_EQUAL_STRING("http://h/c " DIR_ "3c 10\n", readFile(IDX).c_str());
	TEST_ASSERT_FALSE(exists(DIR_ "1a"));
}

/* A change of the file outside HttpFile is read again; a removed file empties the index. */
static void test_outside_changes(void)
{
	TestFile hf;
	long long size;

	writeFile(IDX, "http://h/a " DIR_ "1a 3\n");
	openCache(hf);
	TEST_ASSERT_EQUAL(1, hf.search_uri("http://h/a", 0, 0, &size));
	writeFile(IDX, "http://h/bb " DIR_ "1bb 3\n");
	TEST_ASSERT_EQUAL(0, hf.search_uri("http://h/a", 0, 0, &size));
	TEST_ASSERT_EQUAL(1, hf.search_uri("http://h/bb", 0, 0, &size));
	hf.FlushClassCacheDir();
	TEST_ASSERT_EQUAL(0, hf.search_uri("http://h/bb", 0, 0, &size));
	TEST_ASSERT_EQUAL(-1, hf.sort_index("http://h/bb"));

	/* add_index creates the file again */
	mkdir(DIR_, 0755);
	hf.setName(DIR_ "2c");
	hf.last_modified = "";
	TEST_ASSERT_EQUAL(0, hf.add_index("http://h/c", "", 7));
	TEST_ASSERT_EQUAL_STRING("http://h/c " DIR_ "2c 7\n", readFile(IDX).c_str());
	TEST_ASSERT_EQUAL(1, hf.search_uri("http://h/c", 0, 0, &size));
	TEST_ASSERT_EQUAL(7, (int)size);
}

extern "C" int __wrap_main(int, char **)
{
	startTests();
	UNITY_BEGIN();
	RUN_TEST(test_add_and_find);
	RUN_TEST(test_reads_file);
	RUN_TEST(test_malformed);
	RUN_TEST(test_sort_and_limit);
	RUN_TEST(test_outside_changes);
	return UNITY_END();
}
