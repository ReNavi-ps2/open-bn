/*
 * The moviedata module (/opt0/bn/modules/moviedata.so): the Small natives "moviedata*", which read
 * one user data entry of a movie file (.psm) in a job thread, as a string or as a TIM2 image made
 * into a texture. The movie pages read the title (entry 0) and the thumbnail (entry 3).
 */

#include <stdio.h>
#include <stdlib.h>
#include <malloc.h>
#include <fcntl.h>
#include <iostream.h>
#include <string>
#include "amx.h"

class thJob;

/* How moviedataReadStart returns the entry, its argument kind. */
enum {
	MOVIEDATA_TEXT = 0,  /* a string */
	MOVIEDATA_TIM2 = 1   /* a TIM2 image, made into a texture */
};

/* Result of a read, MoviedataData::state. */
enum {
	READ_NONE = 0,   /* running, not started, or already taken by moviedataReadSync */
	READ_DONE = 1,
	READ_FAILED = 2
};

/* Per-script state of the module, user data "_MVD" of the script. */
struct MoviedataData {
	/* 0x00 */ thJob *job;   /* the read job, until it has finished */
	/* 0x04 */ int kind;     /* MOVIEDATA_TEXT or MOVIEDATA_TIM2 */
	/* 0x08 */ int state;    /* READ_*; moviedataReadSync takes it and sets READ_NONE */
	/* 0x0C */ string text;  /* the string read (MOVIEDATA_TEXT) */
	/* 0x10 */ int texID;    /* the texture made of the image read (MOVIEDATA_TIM2) */
	/* 0x14 */ int texPixelFormat; /* format and sizes of texID, -1 without a texture */
	/* 0x18 */ int texWidth;
	/* 0x1C */ int texHeight;
	/* 0x20 */ int texOrgWidth;
	/* 0x24 */ int texOrgHeight;

	static int instance_count;

	MoviedataData()
	        : job(0), kind(0), state(READ_NONE), texID(0), texPixelFormat(-1), texWidth(-1), texHeight(-1),
	          texOrgWidth(-1), texOrgHeight(-1)
	{
		++instance_count;
	}

	void ReleaseThread();

	~MoviedataData();
}; /* size = 0x28 */

int MoviedataData::instance_count = 0;

#include "app/bnapi.h"
#include "thread/thjob.h"
#include "fs/bbfile.h"
#include "fs/bburl.h"
#include "gfx/tm.h"
#include "gfx/bt2ipu.h"
#include "natives/smallext.h"

static const unsigned int TAG_MVD = 0x44564d5f; /* "_MVD" */

/* Mask of the texture handles seen by scripts, as in the img natives. */
static const int HANDLE_XOR = 0x89f974c3;

/* The handle of texture id as the scripts see it; 0 stays 0. */
static inline int TexHandle(int id)
{
	return id != 0 ? id ^ HANDLE_XOR : 0;
}

/* Read job slots: m_str[0] the URL of the movie file, m_ptr[0] the entry read (followed by a 0
   byte), and the m_int slots below. */
enum {
	MOVIEDATA_JOB_KIND = 0,  /* MOVIEDATA_TEXT or MOVIEDATA_TIM2 */
	MOVIEDATA_JOB_ENTRY = 1, /* index of the user data entry */
	MOVIEDATA_JOB_SIZE = 2   /* size of the entry read */
};

/* Size of the header of a movie file, read as 16-bit words: "PS2S" in words 0 and 1, the version
   (MOVIE_VERSION) in the int of words 2 and 3, the number of user data entries in word 6. The
   table of MovieUserData entries follows it. */
static const unsigned int MOVIE_HEADER_SIZE = 16;
static const int MOVIE_VERSION = 0x100;

/* Entry of the user data table that follows the header. */
struct MovieUserData {
	/* 0x00 */ unsigned int size;
	/* 0x04 */ unsigned int offset; /* from the start of the file */
	/* 0x08 */ int unk_08[2];
}; /* size = 0x10 */

inline MoviedataData::~MoviedataData()
{
	--instance_count;
	ReleaseThread();
	if (texID != 0)
		tmRelease(texID);
}

inline void MoviedataData::ReleaseThread()
{
	if (job) {
		job->abort();
		job->release();
		job = 0;
	}
}

/* Delete callback of the user data: destroys the MoviedataData of the script. */
static void MoviedataDelete(AMX *amx)
{
	MoviedataData *data;

	data = (MoviedataData *)BNAPI::SCRIPT_GET_USERDATA(amx, TAG_MVD);
	if (data != 0)
		delete data;
}

/* Entry points that bn resolves by name after dlopen (app/module.cpp): nothing to do. */
extern "C" void Init()
{}

extern "C" void Exit()
{}

/* Job callbacks, defined after the natives. */
static void MoviedataReadFile(thJob *job);
static bool MoviedataReadDone(thJob *job, void *user);
static void MoviedataReadFree(thJob *job);

/*
 * moviedataReadStart(path[], kind, entry): starts reading the user data entry of the movie file at
 * the URL path in a job thread, as a string (MOVIEDATA_TEXT) or as a TIM2 image (MOVIEDATA_TIM2).
 * A read still running for the script is abandoned.
 */
static cell AMX_NATIVE_CALL n_moviedataReadStart(AMX *amx, cell *params)
{
	string url = BNAPI::CellToString(amx, params[1]);
	MoviedataData *data;

	data = (MoviedataData *)BNAPI::SCRIPT_GET_USERDATA(amx, TAG_MVD);
	if (data != 0) {
		data->ReleaseThread();
	} else {
		data = new MoviedataData;
		BNAPI::SCRIPT_SET_USERDATA(amx, TAG_MVD, data);
		BNAPI::SCRIPT_SET_DESTROY_CALLBACK(amx, TAG_MVD, MoviedataDelete);
	}
	data->kind = params[2];
	data->job = new thJob(amx, MoviedataReadFile, MoviedataReadDone, MoviedataReadFree);
	data->job->m_str[0] = url;
	data->job->m_int[MOVIEDATA_JOB_KIND] = params[2];
	data->job->m_int[MOVIEDATA_JOB_ENTRY] = params[3];
	data->job->addThreadIdleList(1, 10000);
	data->state = READ_NONE;
	return 0;
}

/*
 * moviedataReadSync(buf[], maxlength): 0 while the read runs, 1 when it is done, -1 when it failed,
 * was never started or its result was already taken. On 1 a string is copied into buf, truncated
 * to maxlength cells (maxlength*4-1 characters), and for an image buf[0] receives the texture
 * handle.
 */
static cell AMX_NATIVE_CALL n_moviedataReadSync(AMX *amx, cell *params)
{
	MoviedataData *data;

	data = (MoviedataData *)BNAPI::SCRIPT_GET_USERDATA(amx, TAG_MVD);
	if (data == 0)
		return -1;
	if (data->job != 0)
		return 0;
	if (data->state == READ_DONE) {
		data->state = READ_NONE;

		switch (data->kind) {
		case MOVIEDATA_TEXT: {
			cell *dest;

			if (params[2] * 4 < data->text.length() + 1)
				data->text = data->text.substr(0, params[2] * 4 - 1);
			if (!amx_addr_ok(amx, params[1], data->text.length() + params[1])) {
				amx_RaiseError(amx, AMX_ERR_MEMACCESS);
				return 0;
			}
			amx_GetAddr(amx, params[1], &dest);
			amx_SetString(dest, (char *)data->text.c_str(), 1);
			break;
		}
		case MOVIEDATA_TIM2: {
			cell *dest;

			if (amx_GetAddr(amx, params[1], &dest) == AMX_ERR_NONE)
				*dest = TexHandle(data->texID);
			break;
		}
		}
		return 1;
	}
	data->state = READ_NONE;
	return -1;
}

AMX_NATIVE_INFO FuncTable[] = {
	{ "moviedataReadStart", n_moviedataReadStart },
	{ "moviedataReadSync", n_moviedataReadSync },
	{ 0, 0 },
};

/*
 * First job callback (worker thread): reads the user data entry MOVIEDATA_JOB_ENTRY of the movie
 * file at the URL m_str[0] into a 16-byte aligned buffer, m_ptr[0], with its size in
 * MOVIEDATA_JOB_SIZE. On an error m_ptr[0] stays 0.
 */
static void MoviedataReadFile(thJob *job)
{
	string url = job->m_str[0];
	int entry = job->m_int[MOVIEDATA_JOB_ENTRY];
	string path;

	{
		BBUrl bburl;

		bburl.setUrlString(url);
		path = bburl.getPathString();
	}
	{
		unsigned short header[MOVIE_HEADER_SIZE]; /* MOVIE_HEADER_SIZE bytes of it are read */
		MovieUserData user_data;
		int fd;
		char *buf;

		fd = BBopenCPP(path.c_str(), O_RDONLY);
		if (fd < 0) {
			printf("movie file open error (%s)\n", path.c_str());
			return;
		}
		/* NOTE: bug: the size checks of the reads compare unsigned, so a read error (-1) passes them */
		if (BBreadCPP(fd, header, MOVIE_HEADER_SIZE) < MOVIE_HEADER_SIZE) {
			printf("movie file read error (%s)\n", path.c_str());
			BBcloseCPP(fd);
			return;
		}
		if (header[0] != 0x5350 || header[1] != 0x5332) { /* "PS2S" */
			printf("movie file magic error (%s)\n", path.c_str());
			BBcloseCPP(fd);
			return;
		}
		if (*(int *)&header[2] != MOVIE_VERSION) {
			printf("movie file version error (%s)\n", path.c_str());
			BBcloseCPP(fd);
			return;
		}
		/* NOTE: bug: a negative entry is not rejected */
		if (entry >= header[6]) { /* the number of user data entries */
			printf("movie file num_user_data error (%s)\n", path.c_str());
			BBcloseCPP(fd);
			return;
		}
		if (BBlseekCPP(fd, entry * sizeof(user_data), SEEK_CUR) < 0) {
			printf("movie file seek error (%s)\n", path.c_str());
			BBcloseCPP(fd);
			return;
		}
		if (BBreadCPP(fd, &user_data, sizeof(user_data)) < sizeof(user_data)) {
			printf("movie file read error (%s)\n", path.c_str());
			BBcloseCPP(fd);
			return;
		}
		buf = (char *)memalign(16, user_data.size + 1);
		if (buf == 0) {
			printf("movie file memalign() error (%s:%d)\n", path.c_str(), user_data.size);
			BBcloseCPP(fd);
			return;
		}
		buf[user_data.size] = 0;
		if (BBlseekCPP(fd, user_data.offset, SEEK_SET) < 0) {
			printf("movie file seek error (%s)\n", path.c_str());
			BBcloseCPP(fd);
			free(buf);
			return;
		}
		if (BBreadCPP(fd, buf, user_data.size) < user_data.size) {
			printf("movie file read error (%s)\n", path.c_str());
			BBcloseCPP(fd);
			free(buf);
			return;
		}
		BBcloseCPP(fd);
		job->m_ptr[0] = buf;
		job->m_int[MOVIEDATA_JOB_SIZE] = user_data.size;
	}
}

/*
 * Second job callback (main thread, once the read is over; user is the AMX): stores the entry read
 * in the MoviedataData of the script, as the string or as a texture made of the TIM2 image, which
 * has to be 8 bit (PSMT8) and replaces the previous texture, sets state and ends the job.
 */
static bool MoviedataReadDone(thJob *job, void *user)
{
	AMX *amx = (AMX *)user;
	MoviedataData *data = (MoviedataData *)BNAPI::SCRIPT_GET_USERDATA(amx, TAG_MVD);
	int kind = job->m_int[MOVIEDATA_JOB_KIND];
	unsigned int size = job->m_int[MOVIEDATA_JOB_SIZE];

	switch (kind) {
	case MOVIEDATA_TEXT:
		if (job->m_ptr[0] != 0) {
			data->text = (char *)job->m_ptr[0];
			data->state = READ_DONE;
		} else {
			data->state = READ_FAILED;
		}
		break;
	case MOVIEDATA_TIM2: {
		int id = 0;

		if (job->m_ptr[0] != 0)
			id = Tim2_GetTexID(job->m_ptr[0], size, false);
		if (id != 0 && tmGetPixelFormat(id) != PS2_GS_PSMT8) {
			cout << "tim2 in *.psm need to be 8bit." << endl;
			tmRelease(id);
			id = 0;
		}
		if (id != 0) {
			if (data->texID != 0) {
				tmRelease(data->texID);
				data->texID = 0;
			}
			data->texID = id;
			data->texPixelFormat = tmGetPixelFormat(id);
			data->texWidth = tmGetWidth(id);
			data->texHeight = tmGetHeight(id);
			data->texOrgWidth = tmGetWidth(id);
			data->texOrgHeight = tmGetHeight(id);
			printf("format=%d, w=%d, h=%d, wo=%d, ho=%d\n", data->texPixelFormat, data->texWidth,
			    data->texHeight, data->texOrgWidth, data->texOrgHeight);
			data->state = READ_DONE;
		} else {
			cout << "load tim2 error!" << endl;
			if (data->texID != 0) {
				tmRelease(data->texID);
				data->texID = 0;
			}
			data->texPixelFormat = -1;
			data->texWidth = -1;
			data->texHeight = -1;
			data->texOrgWidth = -1;
			data->texOrgHeight = -1;
			data->state = READ_FAILED;
		}
		break;
	}
	}
	data->ReleaseThread();
	return true;
}

/* Third job callback (when the job is deleted): frees the entry read. */
static void MoviedataReadFree(thJob *job)
{
	if (job->m_ptr[0] != 0)
		free(job->m_ptr[0]);
}
