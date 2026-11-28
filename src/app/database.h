/*
 * Database: a text file of one record per line, keyed through a caller
 * supplied comparison function, with its records kept in memory.
 */

#ifndef DATABASE_H
#define DATABASE_H

#include <string>
#include <vector>
#include <pthread.h>

struct DatabaseIndex;

/* The file lists the records newest first. A new record is appended after an
 * empty line that ends that part, so the records after the empty line are the
 * newest, oldest first; a removal or a reordering rewrites the whole file
 * newest first, through "<name>.bak". Readers of the plain newest first file
 * see the empty line as a record no key matches, and the appended records as
 * the oldest ones. */
class Database {
public:
	typedef int (*Compare)(const char *, const char *, void *);

	Database(const string &name, Compare cmp);
	~Database();

	typedef int (*Visitor)(const char *, void *, bool &);

	void Add(const char *rec);
	vector<string> Find(const char *key, void *arg, int flags);
	int ForEach(Visitor fn, void *arg, int flags);

	/* 0x00 */ string name;
	/* 0x04 */ Compare cmp;
	/* 0x08 */ pthread_mutex_t mutex; /* guards index and the file */
	/* 0x20 */ DatabaseIndex *index;  /* the records, read from the file on first use */
};

#endif
