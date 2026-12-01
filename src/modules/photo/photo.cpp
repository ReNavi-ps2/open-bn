/*
 * The photo module (/opt0/bn/modules/photo.so): the Small natives "photo*", a list of photo paths
 * kept for the pages, dates of the database in local time and Shift-JIS/UTF-8 conversions.
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <string>
#include <vector>
#include "amx.h"
#include "app/stringutil.h"
#include "app/bnapi.h"
#include "app/variables.h"
#include "app/systemoptions.h"
#include "lib/ccc.h"
#include "ime/conkbd.h"
#include "app/jobinit2.h"
#include "natives/smallext.h"

/* Paths added by photoListAdd, in the order they were added. */
static vector<string> photo_list;
static int photo_pos; /* unused, but part of the layout */

/*
 * Entry points that bn resolves by name after dlopen (app/module.cpp). While
 * the module is loaded the USB keyboard uses the key table without the L/R
 * buttons and BB_USB_MEDIACHECK is "ENABLE".
 */
extern "C" void Init()
{
	myUsbKeyboard_Init(gBindKeytableDisableLnRn);
	Variables::SetVariable("BB_USB_MEDIACHECK", "ENABLE");
	photo_list.clear();
}

extern "C" void Exit()
{
	myUsbKeyboard_Init(gBindKeytableDefault);
	Variables::SetVariable("BB_USB_MEDIACHECK", "DISABLE");
	photo_list.clear();
}

static cell AMX_NATIVE_CALL n_photoListClear(AMX *amx, cell *params)
{
	photo_list.clear();
	photo_pos = 0;
	return 0;
}

/* photoListAdd(const path[]) */
static cell AMX_NATIVE_CALL n_photoListAdd(AMX *amx, cell *params)
{
	photo_list.push_back(BNAPI::CellToString(amx, params[1]));
	return 0;
}

static cell AMX_NATIVE_CALL n_photoListNum(AMX *amx, cell *params)
{
	return photo_list.size();
}

/*
 * photoListGet(index, buf[], maxlength): copies the path at index into buf,
 * truncated to maxlength cells (maxlength*4-1 characters).
 */
static cell AMX_NATIVE_CALL n_photoListGet(AMX *amx, cell *params)
{
	if (params[1] < 0 || params[1] >= (cell)photo_list.size()) {
		amx_RaiseError(amx, AMX_ERR_NATIVE);
		return 0;
	}

	string path = photo_list[params[1]];
	if (params[3] * 4 < path.length() + 1)
		path = path.substr(0, params[3] * 4 - 1);

	if (!amx_addr_ok(amx, params[2], path.length() + params[2])) {
		amx_RaiseError(amx, AMX_ERR_MEMACCESS);
		return 0;
	}
	cell *dest;
	amx_GetAddr(amx, params[2], &dest);
	amx_SetString(dest, (char *)path.c_str(), 1);
	return 0;
}

/*
 * photoDateGetFromDB(date_str[], maxlength, date_notation, time_notation):
 * date_str holds a date of the database, "YYYY-MM-DD hh:mm:ss" in UTC with an
 * optional "+zone" suffix, which is ignored; it is rewritten in local time (the
 * time zone and summer time of the system settings), the date in the order of
 * date_notation (0: Y/M/D, 1: M/D/Y, 2: D/M/Y) and the time on 24 hours
 * (time_notation 0, "<date> <time> ") or 12 hours (1, "<date> <time> AM|PM").
 * Out-of-range notations count as 0. A date_str without a space is only cut at
 * '+' and truncated to maxlength cells.
 */
static cell AMX_NATIVE_CALL n_photoDateGetFromDB(AMX *amx, cell *params)
{
	string date = BNAPI::CellToString(amx, params[1]);
	int date_notation = params[3];
	int time_notation = params[4];

	if (date_notation < 0 || date_notation > 2)
		date_notation = 0;
	if (time_notation < 0 || time_notation > 1)
		time_notation = 0;

	string date_part;
	string time_part;
	unsigned int pos;
	cell *dest;

	pos = date.find_first_of("+");
	if (pos != string::npos)
		date.erase(pos, date.length() - pos);

	pos = date.find_first_of(" ");
	if (pos != string::npos) {
		struct tm utc;
		char buf[128];
		time_t secs;
		struct tm *local;
		int offset;

		date_part.insert(0, date, 0, pos);
		time_part.insert(0, date, pos + 1, date.length() - pos - 1);

		/* NOTE: bug: a date or time shorter than "YYYY-MM-DD hh:mm:ss" can make copy throw out_of_range */
		date_part.copy(buf, 4, 0);
		buf[4] = '\0';
		utc.tm_year = atoi(buf) - 1900;
		date_part.copy(buf, 2, 5);
		buf[2] = '\0';
		utc.tm_mon = atoi(buf) - 1;
		date_part.copy(buf, 2, 8);
		buf[2] = '\0';
		utc.tm_mday = atoi(buf);
		time_part.copy(buf, 2, 0);
		buf[2] = '\0';
		utc.tm_hour = atoi(buf);
		time_part.copy(buf, 2, 3);
		buf[2] = '\0';
		utc.tm_min = atoi(buf);
		time_part.copy(buf, 2, 6);
		buf[2] = '\0';
		utc.tm_sec = atoi(buf);

		secs = mktime(&utc); /* NOTE: bug: tm_isdst is never set */
		offset = SysOption.getTimeZone() * 60;
		if (SysOption.getSummerTime() == 1)
			offset += 3600;
		secs += offset;
		local = gmtime(&secs);

		date.erase();
		switch (date_notation) {
		case 0:
			sprintf(buf, "%04d/%02d/%02d ", local->tm_year + 1900, local->tm_mon + 1, local->tm_mday);
			break;
		case 1:
			sprintf(buf, "%02d/%02d/%04d ", local->tm_mon + 1, local->tm_mday, local->tm_year + 1900);
			break;
		case 2:
			sprintf(buf, "%02d/%02d/%04d ", local->tm_mday, local->tm_mon + 1, local->tm_year + 1900);
			break;
		}
		date.insert(0, buf);

		switch (time_notation) {
		case 0:
			sprintf(buf, "%02d:%02d:%02d ", local->tm_hour, local->tm_min, local->tm_sec);
			break;
		case 1:
			sprintf(buf, "%02d:%02d:%02d ", (local->tm_hour + 11) % 12 + 1, local->tm_min, local->tm_sec);
			if (local->tm_hour >= 12 && local->tm_hour < 24) /* redundant as written */
				strcat(buf, "PM");
			else
				strcat(buf, "AM");
			break;
		}
		date.insert(date.length(), buf);
	}

	if (params[2] * 4 < date.length() + 1)
		date = date.substr(0, params[2] * 4 - 1);

	if (!amx_addr_ok(amx, params[1], date.length() + params[1])) {
		amx_RaiseError(amx, AMX_ERR_MEMACCESS);
		return 0;
	}
	amx_GetAddr(amx, params[1], &dest);
	amx_SetString(dest, (char *)date.c_str(), 1);
	return 0;
}

/*
 * photoUTF8toSJIS(dest[], src[]): converts the UTF-8 text src to Shift JIS in
 * dest (at most 251 bytes and the terminator); returns the number of
 * characters converted.
 */
static cell AMX_NATIVE_CALL n_photoUTF8toSJIS(AMX *amx, cell *params)
{
	char buf[256];
	string src = BNAPI::CellToString(amx, params[2]);
	cell *dest;
	int ret;

	ret = sceCccUTF8toSJIS((unsigned char *)buf, 252, (const unsigned char *)src.c_str());
	/* NOTE: bug: checks the range of src, not of dest, which is the one written */
	if (!amx_addr_ok(amx, params[2], params[2] + 255)) {
		amx_RaiseError(amx, AMX_ERR_MEMACCESS);
		return 0;
	}
	amx_GetAddr(amx, params[1], &dest);
	amx_SetString(dest, buf, 1);
	return ret;
}

/* photoSJIStoUTF8(dest[], src[]): as photoUTF8toSJIS, from Shift JIS to UTF-8. */
static cell AMX_NATIVE_CALL n_photoSJIStoUTF8(AMX *amx, cell *params)
{
	char buf[256];
	string src = BNAPI::CellToString(amx, params[2]);
	cell *dest;
	int ret;

	ret = sceCccSJIStoUTF8((unsigned char *)buf, 252, (const unsigned char *)src.c_str());
	/* NOTE: bug: checks the range of src, not of dest, which is the one written */
	if (!amx_addr_ok(amx, params[2], params[2] + 255)) {
		amx_RaiseError(amx, AMX_ERR_MEMACCESS);
		return 0;
	}
	amx_GetAddr(amx, params[1], &dest);
	amx_SetString(dest, buf, 1);
	return ret;
}

AMX_NATIVE_INFO FuncTable[] = {
	{ "photoListClear", n_photoListClear },
	{ "photoListAdd", n_photoListAdd },
	{ "photoListNum", n_photoListNum },
	{ "photoListGet", n_photoListGet },
	{ "photoDateGetFromDB", n_photoDateGetFromDB },
	{ "photoSJIStoUTF8", n_photoSJIStoUTF8 },
	{ "photoUTF8toSJIS", n_photoUTF8toSJIS },
	{ 0, 0 },
};
