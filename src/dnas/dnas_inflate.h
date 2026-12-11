/*
 * Own (not Sony): raw deflate (RFC 1951) decoder for compressed members of plaintext
 * package archives (dnas_ar.c, attr 3). One call decodes one whole block held in memory.
 */

#ifndef DNAS_INFLATE_H
#define DNAS_INFLATE_H

#ifdef __cplusplus
extern "C" {
#endif

/* Decodes the raw deflate stream in[0..inlen) into out[0..outlen). Returns the number of
   bytes written, or a negative value if the stream is corrupt or does not fit in out. */
int dnas_inflate(unsigned char *out, unsigned int outlen, const unsigned char *in, unsigned int inlen);

#ifdef __cplusplus
}
#endif

#endif
