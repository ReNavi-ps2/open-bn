/*
 * The index of the image cache (Database, src/app/database.cpp) on files in
 * the current directory.
 */

#include <stdio.h>
#include <string.h>
#include <unistd.h>
#include <pthread.h>
#include "unity.h"
#include "app/database.h"
#include "support/testutil.h"

#define IDX "imgcache_test.idx"
#define BAK "imgcache_test.idx.bak"

static void writeFile(const char *path, const char *body)
{
	FILE *fp = fopen(path, "wb");

	TEST_ASSERT_NOT_NULL(fp);
	fputs(body, fp);
	fclose(fp);
}

/* 0 if the record starts with the first n bytes of the key */
static int cmpPrefix(const char *key, const char *rec, void *n)
{
	return strncmp(key, rec, (unsigned int)n) == 0 ? 0 : -1;
}

/* The records Find returns for a key prefix, newline and all, concatenated. */
static string findAll(Database &db, const char *key, int flags)
{
	vector<string> found = db.Find(key, (void *)strlen(key), flags);
	string s;

	for (unsigned int i = 0; i < found.size(); i++)
		s += found[i];
	return s;
}

void setUp(void)
{
	unlink(IDX);
	unlink(BAK);
}

void tearDown(void)
{
	unlink(IDX);
	unlink(BAK);
}

/* A file listing its records newest first, as every version writes it. */
static void test_reads_newest_first_file(void)
{
	writeFile(IDX, "k1 a\nk2 b\nk1 c\n");
	Database db(IDX, cmpPrefix);

	TEST_ASSERT_EQUAL_STRING("k1 a\n", findAll(db, "k1 ", 1).c_str());
	TEST_ASSERT_EQUAL_STRING("k1 a\nk1 c\n", findAll(db, "k1 ", 0).c_str());
	TEST_ASSERT_EQUAL_STRING("k2 b\n", findAll(db, "k2", 0).c_str());
	TEST_ASSERT_EQUAL_STRING("", findAll(db, "k3", 0).c_str());
	TEST_ASSERT_EQUAL_STRING("k1 a\nk2 b\nk1 c\n", readFile(IDX).c_str());
}

/* A new record goes after the empty line, the file is otherwise untouched;
   a second instance reads the same order back. */
static void test_add_appends(void)
{
	writeFile(IDX, "b 1\na 1\n");
	{
		Database db(IDX, cmpPrefix);

		db.Add("c 1");
		TEST_ASSERT_EQUAL_STRING("b 1\na 1\n\nc 1\n", readFile(IDX).c_str());
		db.Add("d 1");
		TEST_ASSERT_EQUAL_STRING("b 1\na 1\n\nc 1\nd 1\n", readFile(IDX).c_str());
		TEST_ASSERT_EQUAL_STRING("d 1\nc 1\nb 1\na 1\n", findAll(db, "", 0).c_str());
	}
	Database db(IDX, cmpPrefix);
	TEST_ASSERT_EQUAL_STRING("d 1\nc 1\nb 1\na 1\n", findAll(db, "", 0).c_str());
}

static void test_add_creates_file(void)
{
	Database db(IDX, cmpPrefix);

	db.Add("a 1");
	TEST_ASSERT_EQUAL_STRING("\na 1\n", readFile(IDX).c_str());
	TEST_ASSERT_EQUAL_STRING("a 1\n", findAll(db, "a", 1).c_str());
}

static int s_visited;
static string s_visitOrder;

/* Keeps the first two records it sees. */
static int keepTwo(const char *rec, void *arg, bool &del)
{
	s_visitOrder += rec;
	s_visitOrder += "|";
	if (++s_visited > 2)
		del = true;
	return 0;
}

/* Newest first, appended records included; the removal rewrites the file
   newest first and ends it with the empty line. */
static void test_foreach_removes_oldest(void)
{
	writeFile(IDX, "b 1\na 1\n\nc 1\nd 1\n");
	Database db(IDX, cmpPrefix);

	s_visited = 0;
	s_visitOrder = "";
	db.ForEach(keepTwo, 0, 1);
	TEST_ASSERT_EQUAL_STRING("d 1|c 1|b 1|a 1|", s_visitOrder.c_str());
	TEST_ASSERT_EQUAL_STRING("d 1\nc 1\n\n", readFile(IDX).c_str());
	TEST_ASSERT_EQUAL_INT(-1, access(BAK, F_OK));

	db.Add("e 1");
	TEST_ASSERT_EQUAL_STRING("d 1\nc 1\n\ne 1\n", readFile(IDX).c_str());
	TEST_ASSERT_EQUAL_STRING("e 1\nd 1\nc 1\n", findAll(db, "", 0).c_str());
}

/* Without flags & 1, or with nothing removed, the file stays as it is. */
static void test_foreach_without_removal_keeps_file(void)
{
	writeFile(IDX, "b 1\na 1\n\nc 1\n");
	Database db(IDX, cmpPrefix);

	s_visited = 0;
	db.ForEach(keepTwo, 0, 0);
	TEST_ASSERT_EQUAL_INT(3, s_visited);
	s_visited = -10;
	db.ForEach(keepTwo, 0, 1);
	TEST_ASSERT_EQUAL_STRING("b 1\na 1\n\nc 1\n", readFile(IDX).c_str());
	TEST_ASSERT_EQUAL_STRING("c 1\nb 1\na 1\n", findAll(db, "", 0).c_str());
}

/* A last line with no newline (a power loss during an append) is dropped,
   and the next update rewrites the file rather than append to it. */
static void test_cut_last_line(void)
{
	writeFile(IDX, "b 1\na 1\n\nc 1\nd");
	Database db(IDX, cmpPrefix);

	TEST_ASSERT_EQUAL_STRING("c 1\nb 1\na 1\n", findAll(db, "", 0).c_str());
	db.Add("e 1");
	TEST_ASSERT_EQUAL_STRING("e 1\nc 1\nb 1\na 1\n\n", readFile(IDX).c_str());
}

/* Only "<name>.bak": a rewrite cut between the removal and the rename. */
static void test_bak_when_file_missing(void)
{
	writeFile(BAK, "b 1\na 1\n");
	Database db(IDX, cmpPrefix);

	TEST_ASSERT_EQUAL_STRING("a 1\n", findAll(db, "a", 1).c_str());
	db.Add("c 1");
	TEST_ASSERT_EQUAL_STRING("c 1\nb 1\na 1\n\n", readFile(IDX).c_str());
	TEST_ASSERT_EQUAL_INT(-1, access(BAK, F_OK));
}

/* Extra empty lines are dropped by the next rewrite. */
static void test_extra_empty_lines(void)
{
	writeFile(IDX, "b 1\n\na 1\n\r\nc 1\n");
	Database db(IDX, cmpPrefix);

	TEST_ASSERT_EQUAL_STRING("c 1\na 1\nb 1\n", findAll(db, "", 0).c_str());
	db.Add("d 1");
	TEST_ASSERT_EQUAL_STRING("d 1\nc 1\na 1\nb 1\n\n", readFile(IDX).c_str());
}

/* flags & 2 makes the records found the newest ones. */
static void test_find_moves_to_front(void)
{
	writeFile(IDX, "c 1\nb 1\na 1\nb 2\n");
	Database db(IDX, cmpPrefix);

	TEST_ASSERT_EQUAL_STRING("b 1\nb 2\n", findAll(db, "b", 2).c_str());
	TEST_ASSERT_EQUAL_STRING("b 1\nb 2\nc 1\na 1\n\n", readFile(IDX).c_str());
	TEST_ASSERT_EQUAL_STRING("a 1\n", findAll(db, "a", 3).c_str());
	TEST_ASSERT_EQUAL_STRING("a 1\nb 1\nb 2\nc 1\n\n", readFile(IDX).c_str());
}

static int recordVisitor(const char *rec, void *arg, bool &del)
{
	*(string *)arg += rec;
	*(string *)arg += "|";
	return 0;
}

/* Trailing carriage returns are not part of the record for cmp and the
   visitor; Find returns the line as it is. */
static void test_crlf(void)
{
	string seen;

	writeFile(IDX, "a 1\r\nb 1\n");
	Database db(IDX, cmpPrefix);

	TEST_ASSERT_EQUAL_STRING("a 1\r\n", findAll(db, "a 1", 1).c_str());
	TEST_ASSERT_EQUAL_INT(0, (int)db.Find("a 1\r", (void *)4, 1).size());
	db.ForEach(recordVisitor, &seen, 0);
	TEST_ASSERT_EQUAL_STRING("a 1|b 1|", seen.c_str());
}

/* Past 64 appended records Add rewrites the file. */
static void test_appends_then_rewrite(void)
{
	char rec[32];
	string expect;
	unsigned int i;

	{
		Database db(IDX, cmpPrefix);

		for (i = 0; i < 70; i++) {
			sprintf(rec, "r%02d x", i);
			db.Add(rec);
		}
	}
	string file = readFile(IDX);
	/* 65 records (64 appends, then a rewrite with the 65th), the empty
	   line, 5 appended */
	TEST_ASSERT_EQUAL_INT(0, strncmp(file.c_str(), "r64 x\nr63 x\n", 12));
	TEST_ASSERT_TRUE(file.find("r00 x\n\nr65 x\n") != string::npos);
	TEST_ASSERT_EQUAL_INT(0, strcmp(file.c_str() + file.length() - 6, "r69 x\n"));

	Database db(IDX, cmpPrefix);
	for (i = 70; i-- > 0;) {
		sprintf(rec, "r%02d x\n", i);
		expect += rec;
	}
	TEST_ASSERT_EQUAL_STRING(expect.c_str(), findAll(db, "", 0).c_str());
}

static Database *s_shared;

/* Adds 100 records of its own, each looked up right after. */
static void *addRecords(void *arg)
{
	char rec[32];
	long t = (long)arg;
	long bad = 0;

	for (int i = 0; i < 100; i++) {
		sprintf(rec, "t%ld %03d", t, i);
		s_shared->Add(rec);
		if (s_shared->Find(rec, (void *)strlen(rec), 1).size() != 1)
			bad++;
		if (i % 10 == 9) {
			string seen;
			s_shared->ForEach(recordVisitor, &seen, 1);
		}
	}
	return (void *)bad;
}

/* Three threads at once, as the three decoder threads: every record is
   there, each thread's in its order, in memory and in the file. */
static void test_threads(void)
{
	pthread_t th[3];
	void *bad;
	long t;

	s_shared = new Database(IDX, cmpPrefix);
	for (t = 0; t < 3; t++)
		TEST_ASSERT_EQUAL_INT(0, pthread_create(&th[t], 0, addRecords, (void *)t));
	for (t = 0; t < 3; t++) {
		pthread_join(th[t], &bad);
		TEST_ASSERT_EQUAL_INT(0, (long)bad);
	}
	TEST_ASSERT_EQUAL_INT(300, (int)s_shared->Find("t", (void *)1, 0).size());
	delete s_shared;

	Database db(IDX, cmpPrefix);
	for (t = 0; t < 3; t++) {
		char key[8];

		sprintf(key, "t%ld ", t);
		vector<string> found = db.Find(key, (void *)strlen(key), 0);
		TEST_ASSERT_EQUAL_INT(100, (int)found.size());
		for (int i = 0; i < 100; i++) {
			char rec[32];

			sprintf(rec, "t%ld %03d\n", t, 99 - i);
			TEST_ASSERT_EQUAL_STRING(rec, found[i].c_str());
		}
	}
}

extern "C" int __wrap_main(int, char **)
{
	startTests();
	UNITY_BEGIN();
	RUN_TEST(test_reads_newest_first_file);
	RUN_TEST(test_add_appends);
	RUN_TEST(test_add_creates_file);
	RUN_TEST(test_foreach_removes_oldest);
	RUN_TEST(test_foreach_without_removal_keeps_file);
	RUN_TEST(test_cut_last_line);
	RUN_TEST(test_bak_when_file_missing);
	RUN_TEST(test_extra_empty_lines);
	RUN_TEST(test_find_moves_to_front);
	RUN_TEST(test_crlf);
	RUN_TEST(test_appends_then_rewrite);
	RUN_TEST(test_threads);
	return UNITY_END();
}
