/*
 * Own (not Sony): raw deflate (RFC 1951) decoder, after the structure of zlib's
 * contrib/puff, with a 9-bit lookup table per Huffman code for speed on the EE.
 * Decodes a whole block held in memory: package members are compressed in blocks
 * (make_pkg.py --compress), so no sliding window across calls is needed.
 */

#include <string.h>

#include "dnas_inflate.h"

#define MAXBITS 15
#define FASTBITS 9
#define MAXLCODES 286
#define MAXDCODES 30
#define FIXLCODES 288

struct inf_state {
	unsigned char *out;
	unsigned int outlen;
	unsigned int outcnt;
	const unsigned char *in;
	unsigned int inlen;
	unsigned int incnt;
	unsigned int bitbuf;
	int bitcnt;
};

struct inf_huff {
	short count[MAXBITS + 1];
	short symbol[FIXLCODES];
	/* fast[peek of FASTBITS bits] = (code length << 9) | symbol, 0 if the code is longer */
	unsigned short fast[1 << FASTBITS];
};

/* Tops the bit buffer up to more than 24 bits while input remains. */
static void inf_fill(struct inf_state *s)
{
	while (s->bitcnt <= 24 && s->incnt < s->inlen) {
		s->bitbuf |= (unsigned int)s->in[s->incnt++] << s->bitcnt;
		s->bitcnt += 8;
	}
}

/* Returns need (0..16) bits, least significant first; -1 past the end of the input. */
static int inf_bits(struct inf_state *s, int need)
{
	int val;

	if (s->bitcnt < need) {
		inf_fill(s);
		if (s->bitcnt < need)
			return -1;
	}
	val = (int)(s->bitbuf & ((1U << need) - 1));
	s->bitbuf >>= need;
	s->bitcnt -= need;
	return val;
}

/* A stored block: LEN, NLEN, then LEN bytes (the buffered whole bytes first). */
static int inf_stored(struct inf_state *s)
{
	int len, nlen;

	s->bitbuf >>= s->bitcnt & 7;
	s->bitcnt -= s->bitcnt & 7;
	len = inf_bits(s, 16);
	nlen = inf_bits(s, 16);
	if (len < 0 || nlen < 0 || len != (~nlen & 0xffff))
		return -2;
	if (s->outcnt + len > s->outlen)
		return -1;
	while (len > 0 && s->bitcnt >= 8) {
		s->out[s->outcnt++] = (unsigned char)inf_bits(s, 8);
		len--;
	}
	if (s->incnt + len > s->inlen)
		return -2;
	memcpy(s->out + s->outcnt, s->in + s->incnt, len);
	s->outcnt += len;
	s->incnt += len;
	return 0;
}

/* Builds the canonical code of n lengths; returns 0 if complete, > 0 if incomplete, < 0 if
   over-subscribed. The lookup table holds every code of at most FASTBITS bits, bit-reversed. */
static int inf_construct(struct inf_huff *h, const short *length, int n)
{
	short offs[MAXBITS + 1];
	unsigned short next[MAXBITS + 2];
	int symbol, len, left, code, rev, i;

	for (len = 0; len <= MAXBITS; len++)
		h->count[len] = 0;
	for (symbol = 0; symbol < n; symbol++)
		h->count[length[symbol]]++;
	memset(h->fast, 0, sizeof(h->fast));
	if (h->count[0] == n)
		return 0;
	left = 1;
	for (len = 1; len <= MAXBITS; len++) {
		left <<= 1;
		left -= h->count[len];
		if (left < 0)
			return left;
	}
	offs[1] = 0;
	for (len = 1; len < MAXBITS; len++)
		offs[len + 1] = offs[len] + h->count[len];
	for (symbol = 0; symbol < n; symbol++)
		if (length[symbol] != 0)
			h->symbol[offs[length[symbol]]++] = (short)symbol;

	code = 0;
	for (len = 1; len <= MAXBITS; len++) {
		next[len] = (unsigned short)code;
		code = (code + h->count[len]) << 1;
	}
	for (symbol = 0; symbol < n; symbol++) {
		len = length[symbol];
		if (len == 0 || len > FASTBITS)
			continue;
		code = next[len]++;
		rev = 0;
		for (i = 0; i < len; i++)
			rev |= ((code >> i) & 1) << (len - 1 - i);
		for (i = rev; i < (1 << FASTBITS); i += 1 << len)
			h->fast[i] = (unsigned short)((len << 9) | symbol);
	}
	return left;
}

/* Decodes one symbol: the lookup table when the code is short, else bit by bit. */
static int inf_decode(struct inf_state *s, const struct inf_huff *h)
{
	int code, first, count, index, len, bit;
	unsigned int e;

	inf_fill(s);
	e = h->fast[s->bitbuf & ((1 << FASTBITS) - 1)];
	if (e != 0 && (int)(e >> 9) <= s->bitcnt) {
		s->bitbuf >>= e >> 9;
		s->bitcnt -= e >> 9;
		return (int)(e & 0x1ff);
	}
	code = first = index = 0;
	for (len = 1; len <= MAXBITS; len++) {
		bit = inf_bits(s, 1);
		if (bit < 0)
			return -10;
		code |= bit;
		count = h->count[len];
		if (code - count < first)
			return h->symbol[index + (code - first)];
		index += count;
		first += count;
		first <<= 1;
		code <<= 1;
	}
	return -10;
}

static const short lbase[29] = { 3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99,
	115, 131, 163, 195, 227, 258 };
static const short lext[29] = { 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0 };
static const short dbase[30] = { 1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025,
	1537, 2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577 };
static const short dext[30] = { 0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12,
	12, 13, 13 };

/* The literal/length and distance codes of one block, up to the end-of-block code. */
static int inf_codes(struct inf_state *s, const struct inf_huff *lencode, const struct inf_huff *distcode)
{
	int symbol, len, e;
	unsigned int dist;

	for (;;) {
		symbol = inf_decode(s, lencode);
		if (symbol < 0)
			return symbol;
		if (symbol < 256) {
			if (s->outcnt == s->outlen)
				return -1;
			s->out[s->outcnt++] = (unsigned char)symbol;
		} else if (symbol == 256) {
			return 0;
		} else {
			symbol -= 257;
			if (symbol >= 29)
				return -10;
			e = inf_bits(s, lext[symbol]);
			if (e < 0)
				return -2;
			len = lbase[symbol] + e;
			symbol = inf_decode(s, distcode);
			if (symbol < 0)
				return symbol;
			if (symbol >= 30)
				return -10;
			e = inf_bits(s, dext[symbol]);
			if (e < 0)
				return -2;
			dist = dbase[symbol] + e;
			if (dist > s->outcnt)
				return -11;
			if (s->outcnt + len > s->outlen)
				return -1;
			while (len--) {
				s->out[s->outcnt] = s->out[s->outcnt - dist];
				s->outcnt++;
			}
		}
	}
}

static struct inf_huff g_fixlen, g_fixdist, g_dynlen, g_dyndist;
static int g_fixed_ready;

static int inf_fixed(struct inf_state *s)
{
	if (!g_fixed_ready) {
		short lengths[FIXLCODES];
		int symbol;

		for (symbol = 0; symbol < 144; symbol++)
			lengths[symbol] = 8;
		for (; symbol < 256; symbol++)
			lengths[symbol] = 9;
		for (; symbol < 280; symbol++)
			lengths[symbol] = 7;
		for (; symbol < FIXLCODES; symbol++)
			lengths[symbol] = 8;
		inf_construct(&g_fixlen, lengths, FIXLCODES);
		for (symbol = 0; symbol < MAXDCODES; symbol++)
			lengths[symbol] = 5;
		inf_construct(&g_fixdist, lengths, MAXDCODES);
		g_fixed_ready = 1;
	}
	return inf_codes(s, &g_fixlen, &g_fixdist);
}

static int inf_dynamic(struct inf_state *s)
{
	static const short order[19] = { 16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15 };
	short lengths[MAXLCODES + MAXDCODES];
	int nlen, ndist, ncode, index, err, symbol, len, rep;

	nlen = inf_bits(s, 5);
	ndist = inf_bits(s, 5);
	ncode = inf_bits(s, 4);
	if (nlen < 0 || ndist < 0 || ncode < 0)
		return -2;
	nlen += 257;
	ndist += 1;
	ncode += 4;
	if (nlen > MAXLCODES || ndist > MAXDCODES)
		return -3;
	for (index = 0; index < ncode; index++) {
		len = inf_bits(s, 3);
		if (len < 0)
			return -2;
		lengths[order[index]] = (short)len;
	}
	for (; index < 19; index++)
		lengths[order[index]] = 0;
	if (inf_construct(&g_dynlen, lengths, 19) != 0)
		return -4;
	index = 0;
	while (index < nlen + ndist) {
		symbol = inf_decode(s, &g_dynlen);
		if (symbol < 0)
			return symbol;
		if (symbol < 16) {
			lengths[index++] = (short)symbol;
			continue;
		}
		len = 0;
		if (symbol == 16) {
			if (index == 0)
				return -5;
			len = lengths[index - 1];
			rep = inf_bits(s, 2);
			rep = rep < 0 ? -1 : 3 + rep;
		} else if (symbol == 17) {
			rep = inf_bits(s, 3);
			rep = rep < 0 ? -1 : 3 + rep;
		} else {
			rep = inf_bits(s, 7);
			rep = rep < 0 ? -1 : 11 + rep;
		}
		if (rep < 0)
			return -2;
		if (index + rep > nlen + ndist)
			return -6;
		while (rep--)
			lengths[index++] = (short)len;
	}
	if (lengths[256] == 0)
		return -9;
	err = inf_construct(&g_dynlen, lengths, nlen);
	if (err < 0 || (err > 0 && nlen - g_dynlen.count[0] != 1))
		return -7;
	err = inf_construct(&g_dyndist, lengths + nlen, ndist);
	if (err < 0 || (err > 0 && ndist - g_dyndist.count[0] != 1))
		return -8;
	return inf_codes(s, &g_dynlen, &g_dyndist);
}

int dnas_inflate(unsigned char *out, unsigned int outlen, const unsigned char *in, unsigned int inlen)
{
	struct inf_state s;
	int last, type, err;

	s.out = out;
	s.outlen = outlen;
	s.outcnt = 0;
	s.in = in;
	s.inlen = inlen;
	s.incnt = 0;
	s.bitbuf = 0;
	s.bitcnt = 0;
	do {
		last = inf_bits(&s, 1);
		type = inf_bits(&s, 2);
		if (last < 0 || type < 0)
			return -2;
		if (type == 0)
			err = inf_stored(&s);
		else if (type == 1)
			err = inf_fixed(&s);
		else if (type == 2)
			err = inf_dynamic(&s);
		else
			err = -1;
		if (err != 0)
			return err < 0 ? err : -1;
	} while (!last);
	return (int)s.outcnt;
}
