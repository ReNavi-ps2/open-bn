/*
 * Database methods: record add, search and visit on the records in memory,
 * and the file updates, an append per new record or a rewrite through ".bak".
 */

#include "database.h"

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <fcntl.h>

/* records Add appends to the file before it rewrites it instead */
#define MAX_APPENDED 64

struct DatabaseIndex {
	vector<string> records; /* oldest first, without the newline */
	int appended;           /* records after the empty line in the file */
	bool marked;            /* the file has the empty line */
	bool rewrite;           /* the file differs from records: the next update rewrites it */
};

/* Reads one line, without its newline. Returns 0 for a line, 1 at the end of
   the file, 2 for a last line with no newline. */
static int readLine(FILE *fp, string &out)
{
	char buf[256];
	unsigned int n;

	out.erase();
	for (;;) {
		if (fgets(buf, sizeof(buf), fp) == 0)
			return out.empty() ? 1 : 2;
		n = strlen(buf);
		if (n > 0 && buf[n - 1] == '\n') {
			out.append(buf, n - 1);
			return 0;
		}
		out.append(buf, n);
	}
}

static bool isBlank(const string &line)
{
	return line.find_first_not_of("\r") == string::npos;
}

/* Reads the records of the file, or of "<name>.bak" when only that one exists
   (a rewrite cut between the removal of the file and the rename). A last line
   with no newline is a record cut by a power loss: it is dropped. */
static DatabaseIndex *loadIndex(const string &name)
{
	DatabaseIndex *idx = new DatabaseIndex;
	vector<string> head;
	string line;
	FILE *fp;
	int r;

	idx->appended = 0;
	idx->marked = false;
	idx->rewrite = false;

	fp = fopen(name.c_str(), "r");
	if (fp == 0) {
		fp = fopen((name + ".bak").c_str(), "r");
		if (fp == 0)
			return idx;
		idx->rewrite = true;
	}
	while ((r = readLine(fp, line)) == 0) {
		if (isBlank(line)) {
			if (idx->marked)
				idx->rewrite = true;
			idx->marked = true;
		} else if (idx->marked) {
			idx->records.push_back(line);
			idx->appended++;
		} else {
			head.push_back(line);
		}
	}
	if (r == 2)
		idx->rewrite = true;
	fclose(fp);

	/* head is newest first, the appended records follow it in time */
	idx->records.insert(idx->records.begin(), head.rbegin(), head.rend());
	return idx;
}

static DatabaseIndex *getIndex(Database *db)
{
	if (db->index == 0)
		db->index = loadIndex(db->name);
	return db->index;
}

/* Writes the records newest first and the empty line to "<name>.bak", then
   renames it over the file: a power loss leaves one of the two whole. */
static void writeIndex(const string &name, DatabaseIndex *idx)
{
	string bak = name + ".bak";
	FILE *fp;
	int ok = 1;

	fp = fopen(bak.c_str(), "w");
	if (fp == 0) {
		perror("fopen");
		idx->rewrite = true;
		return;
	}
	for (unsigned int i = idx->records.size(); i-- > 0;) {
		if (fputs(idx->records[i].c_str(), fp) == EOF || putc('\n', fp) == EOF) {
			ok = 0;
			break;
		}
	}
	if (ok && (putc('\n', fp) == EOF || fflush(fp) != 0 || fsync(fileno(fp)) != 0))
		ok = 0;
	if (fclose(fp) != 0)
		ok = 0;
	if (!ok || rename(bak.c_str(), name.c_str()) != 0) {
		perror(bak.c_str());
		remove(bak.c_str());
		idx->rewrite = true;
		return;
	}
	idx->appended = 0;
	idx->marked = true;
	idx->rewrite = false;
}

/* Appends a record to the file in one write, after the empty line (written
   first when the file has none). */
static void appendRecord(const string &name, DatabaseIndex *idx, const string &rec)
{
	string buf;
	int fd;
	int n;

	if (!idx->marked)
		buf = "\n";
	buf += rec;
	buf += "\n";

	fd = open(name.c_str(), O_WRONLY | O_APPEND | O_CREAT, 0666);
	if (fd < 0) {
		perror(name.c_str());
		idx->rewrite = true;
		return;
	}
	n = write(fd, buf.data(), buf.length());
	close(fd);
	if (n != (int)buf.length()) {
		/* a partial line would join the next one */
		perror(name.c_str());
		idx->rewrite = true;
		return;
	}
	idx->marked = true;
	idx->appended++;
}

/* Calls cmp on a record without its trailing carriage returns. */
static int compareRecord(Database *db, const char *key, const string &rec, void *arg)
{
	if (rec.empty() || rec[rec.length() - 1] != '\r')
		return db->cmp(key, rec.c_str(), arg);
	string t(rec, 0, rec.find_last_not_of("\r") + 1);
	return db->cmp(key, t.c_str(), arg);
}

/* Adds a record (passed without its newline) as the newest one. */
void Database::Add(const char *rec)
{
	DatabaseIndex *idx;

	pthread_mutex_lock(&mutex);
	idx = getIndex(this);
	idx->records.push_back(rec);
	if (idx->rewrite || idx->appended >= MAX_APPENDED)
		writeIndex(name, idx);
	else
		appendRecord(name, idx, idx->records.back());
	pthread_mutex_unlock(&mutex);
}

/* Returns the records cmp(key, record, arg) accepts, newest first and with
   their newline: flags & 1 stops at the first one, flags & 2 makes them the
   newest records. */
vector<string> Database::Find(const char *key, void *arg, int flags)
{
	vector<string> found;
	vector<string> moved;
	DatabaseIndex *idx;

	pthread_mutex_lock(&mutex);
	idx = getIndex(this);
	vector<string> &recs = idx->records;
	for (unsigned int i = recs.size(); i-- > 0;) {
		if (compareRecord(this, key, recs[i], arg) != 0)
			continue;
		found.push_back(recs[i] + "\n");
		if (flags & 2) {
			moved.push_back(recs[i]);
			recs.erase(recs.begin() + i);
		}
		if (flags & 1)
			break;
	}
	if (moved.size() != 0) {
		/* the first record found stays the newest */
		recs.insert(recs.end(), moved.rbegin(), moved.rend());
		writeIndex(name, idx);
	}
	pthread_mutex_unlock(&mutex);
	return found;
}

/* Calls fn on every record, newest first and without the newline; with
   flags & 1 the records it sets the flag of are removed. */
int Database::ForEach(Visitor fn, void *arg, int flags)
{
	DatabaseIndex *idx;
	int removed = 0;

	pthread_mutex_lock(&mutex);
	idx = getIndex(this);
	vector<string> &recs = idx->records;
	for (unsigned int i = recs.size(); i-- > 0;) {
		bool del = false;
		const string &rec = recs[i];

		if (rec.empty() || rec[rec.length() - 1] != '\r') {
			fn(rec.c_str(), arg, del);
		} else {
			string t(rec, 0, rec.find_last_not_of("\r") + 1);
			fn(t.c_str(), arg, del);
		}
		if ((flags & 1) && del) {
			recs.erase(recs.begin() + i);
			removed++;
		}
	}
	if (removed != 0 || ((flags & 1) && idx->rewrite))
		writeIndex(name, idx);
	pthread_mutex_unlock(&mutex);
	return 0;
}

Database::Database(const string &name, Compare cmp) : name(name), cmp(cmp), index(0)
{
	pthread_mutex_init(&mutex, 0);
}

Database::~Database()
{
	delete index;
}
