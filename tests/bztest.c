/* libbz2 1.0.8 test for the native-hunk gcc/ld WarpOS route.
 *
 * Blocks 2-4 are upstream's own Makefile test target, run from a single
 * embedded 235-byte seed: sample3.bz2 must decompress (in small mode, as
 * "bzip2 -ds" does) to 120244 bytes, and recompressing that at
 * blockSize100k=3 must reproduce the seed byte for byte.
 *
 * crc32() comes from the zlib installed earlier today, so this also
 * exercises that.
 *
 * Returns the bitmask + 128, so the Shell RC is 1151 on a full pass.
 * Files go to PROGDIR:, never RAM:.
 */

#include <stdio.h>
#include <string.h>
#include <bzlib.h>
#include <zlib.h>

#include "sample3_bz2.h"

#define BIT(n) (1UL << (n))

#define REFSZ	131072
#define RAWSZ	65536
#define COMPSZ	80000

static unsigned char ref[REFSZ];	/* decompressed sample3  */
static unsigned char ref2[REFSZ];	/* ditto, small=0        */
static unsigned char recomp[2048];	/* recompressed sample3  */
static unsigned char raw[RAWSZ];
static unsigned char comp[COMPSZ];
static unsigned char back[RAWSZ + 1024];

#define BZPATH  "PROGDIR:bztest.bz2"
#define BZPATH2 "PROGDIR:bztest2.bz2"

static void fill_raw(void)
{
	unsigned long i;
	unsigned long s = 12345;

	for (i = 0; i < RAWSZ; i++) {
		s = s * 1103515245UL + 12345UL;
		/* mostly a repeating pattern, with occasional noise, so it
		 * compresses but is not degenerate */
		raw[i] = (unsigned char)(((i % 251) ^ ((s >> 16) & 7)) & 0xff);
	}
}

int main(void)
{
	unsigned long flags = 0;

	fill_raw();

	printf("libbz2 test  seed %u bytes, expecting %u out\n",
	       SAMPLE3_BZ2_LEN, SAMPLE3_REF_LEN);

	/* --- 1. version --- */
	{
		const char *v = BZ2_bzlibVersion();
		int ok = v && !strncmp(v, "1.0.8", 5);

		printf("version    \"%s\"  %s\n", v ? v : "(null)",
		       ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(0);
	}

	/* --- 2. the embedded seed's own crc, so we know it survived --- */
	{
		unsigned long c = crc32(0L, sample3_bz2, SAMPLE3_BZ2_LEN);
		int ok = (c == SAMPLE3_BZ2_CRC);

		printf("seed       crc32=%08lx (want %08lx)  %s\n",
		       c, (unsigned long)SAMPLE3_BZ2_CRC, ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(1);
	}

	/* --- 3. decompress in SMALL mode, as "bzip2 -ds" does --- */
	{
		unsigned int dlen = REFSZ;
		int r = BZ2_bzBuffToBuffDecompress((char *)ref, &dlen,
						   (char *)sample3_bz2,
						   SAMPLE3_BZ2_LEN, 1, 0);
		unsigned long c = (r == BZ_OK) ? crc32(0L, ref, dlen) : 0;
		int ok = (r == BZ_OK) && (dlen == SAMPLE3_REF_LEN)
		      && (c == SAMPLE3_REF_CRC);

		printf("small=1    rc=%d len=%u crc32=%08lx  %s\n",
		       r, dlen, c, ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(2);
	}

	/* --- 4. the same in normal mode, and it must agree --- */
	{
		unsigned int dlen = REFSZ;
		int r = BZ2_bzBuffToBuffDecompress((char *)ref2, &dlen,
						   (char *)sample3_bz2,
						   SAMPLE3_BZ2_LEN, 0, 0);
		int ok = (r == BZ_OK) && (dlen == SAMPLE3_REF_LEN)
		      && !memcmp(ref2, ref, SAMPLE3_REF_LEN);

		printf("small=0    rc=%d len=%u identical to small=1: %d  %s\n",
		       r, dlen, (int)!memcmp(ref2, ref, SAMPLE3_REF_LEN),
		       ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(3);
	}

	/* --- 5. recompress at level 3: must reproduce the seed exactly --- */
	{
		unsigned int clen = sizeof recomp;
		int r = BZ2_bzBuffToBuffCompress((char *)recomp, &clen,
						 (char *)ref, SAMPLE3_REF_LEN,
						 3, 0, 0);
		int same = (clen == SAMPLE3_BZ2_LEN)
			&& !memcmp(recomp, sample3_bz2, SAMPLE3_BZ2_LEN);
		int ok = (r == BZ_OK) && same;

		printf("recompress rc=%d len=%u (want %u) identical=%d  %s\n",
		       r, clen, SAMPLE3_BZ2_LEN, same, ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(4);
	}

	/* --- 6. BuffToBuff round trip on generated data --- */
	{
		unsigned int clen = COMPSZ;
		unsigned int blen = sizeof back;
		int r1 = BZ2_bzBuffToBuffCompress((char *)comp, &clen,
						  (char *)raw, RAWSZ, 9, 0, 0);
		int r2 = BZ2_bzBuffToBuffDecompress((char *)back, &blen,
						    (char *)comp, clen, 0, 0);
		int ok = (r1 == BZ_OK) && (r2 == BZ_OK) && (blen == RAWSZ)
		      && !memcmp(back, raw, RAWSZ);

		printf("roundtrip  %u -> %u -> %u  rc=%d/%d  %s\n",
		       RAWSZ, clen, blen, r1, r2, ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(5);
	}

	/* --- 7. the streaming API, fed in small chunks --- */
	{
		bz_stream s;
		unsigned int produced = 0;
		int ok = 0;
		int rc = -999;

		memset(&s, 0, sizeof s);
		if (BZ2_bzCompressInit(&s, 9, 0, 0) == BZ_OK) {
			unsigned long off = 0;

			s.next_out  = (char *)comp;
			s.avail_out = COMPSZ;
			while (off < RAWSZ) {
				unsigned int chunk =
				    (RAWSZ - off > 997) ? 997 : (RAWSZ - off);

				s.next_in  = (char *)(raw + off);
				s.avail_in = chunk;
				rc = BZ2_bzCompress(&s, BZ_RUN);
				if (rc != BZ_RUN_OK)
					break;
				off += chunk - s.avail_in;
			}
			do {
				rc = BZ2_bzCompress(&s, BZ_FINISH);
			} while (rc == BZ_FINISH_OK);
			produced = COMPSZ - s.avail_out;
			BZ2_bzCompressEnd(&s);

			if (rc == BZ_STREAM_END) {
				bz_stream d;

				memset(&d, 0, sizeof d);
				if (BZ2_bzDecompressInit(&d, 0, 0) == BZ_OK) {
					d.next_in   = (char *)comp;
					d.avail_in  = produced;
					d.next_out  = (char *)back;
					d.avail_out = sizeof back;
					rc = BZ2_bzDecompress(&d);
					ok = (rc == BZ_STREAM_END)
					  && ((sizeof back) - d.avail_out == RAWSZ)
					  && !memcmp(back, raw, RAWSZ);
					BZ2_bzDecompressEnd(&d);
				}
			}
		}
		printf("stream     compressed to %u, decompress rc=%d  %s\n",
		       produced, rc, ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(6);
	}

	/* --- 8. corrupt input must be rejected, not crash --- */
	{
		unsigned int clen = COMPSZ;
		unsigned int blen = sizeof back;
		int r1 = BZ2_bzBuffToBuffCompress((char *)comp, &clen,
						  (char *)raw, RAWSZ, 9, 0, 0);
		int r2;

		comp[14] ^= 0xFF;
		comp[clen / 2] ^= 0xFF;
		comp[clen - 2] ^= 0xFF;
		r2 = BZ2_bzBuffToBuffDecompress((char *)back, &blen,
						(char *)comp, clen, 0, 0);
		{
			int ok = (r1 == BZ_OK) && (r2 != BZ_OK);

			printf("corrupt    rc=%d (wanted non-zero)  %s\n",
			       r2, ok ? "ok" : "WRONG");
			if (ok)
				flags |= BIT(7);
		}
	}

	/* --- 9. the FILE* API: bzWriteOpen / bzRead --- */
	{
		FILE *f;
		BZFILE *bz;
		int bzerr = BZ_OK;
		int ok = 0;
		int got = -1;

		f = fopen(BZPATH, "wb");
		if (!f) {
			printf("fileapi    fopen(\"%s\",\"wb\") failed  WRONG\n",
			       BZPATH);
		} else {
			bz = BZ2_bzWriteOpen(&bzerr, f, 9, 0, 0);
			if (bz && bzerr == BZ_OK) {
				BZ2_bzWrite(&bzerr, bz, (void *)raw, RAWSZ);
				BZ2_bzWriteClose(&bzerr, bz, 0, NULL, NULL);
			}
			fclose(f);

			f = fopen(BZPATH, "rb");
			if (!f) {
				printf("fileapi    reopen failed  WRONG\n");
			} else {
				bzerr = BZ_OK;
				bz = BZ2_bzReadOpen(&bzerr, f, 0, 0, NULL, 0);
				if (bz && bzerr == BZ_OK) {
					got = BZ2_bzRead(&bzerr, bz,
							 back, sizeof back);
					BZ2_bzReadClose(&bzerr, bz);
				}
				fclose(f);
				ok = (got == RAWSZ) && !memcmp(back, raw, RAWSZ);
				printf("fileapi    read=%d match=%d  %s\n", got,
				       (int)!memcmp(back, raw, RAWSZ),
				       ok ? "ok" : "WRONG");
			}
		}
		if (ok)
			flags |= BIT(8);
	}

	/* --- 10. the bzopen convenience API --- */
	{
		BZFILE *b = BZ2_bzopen(BZPATH2, "wb9");
		int ok = 0;
		int wrote = -1, red = -1;

		if (!b) {
			printf("bzopen     BZ2_bzopen(\"%s\",\"wb9\") failed  WRONG\n",
			       BZPATH2);
		} else {
			wrote = BZ2_bzwrite(b, (void *)raw, RAWSZ);
			BZ2_bzclose(b);

			b = BZ2_bzopen(BZPATH2, "rb");
			if (!b) {
				printf("bzopen     reopen failed  WRONG\n");
			} else {
				red = BZ2_bzread(b, back, sizeof back);
				BZ2_bzclose(b);
				ok = (wrote == RAWSZ) && (red == RAWSZ)
				  && !memcmp(back, raw, RAWSZ);
				printf("bzopen     wrote=%d read=%d match=%d  %s\n",
				       wrote, red,
				       (int)!memcmp(back, raw, RAWSZ),
				       ok ? "ok" : "WRONG");
			}
		}
		if (ok)
			flags |= BIT(9);
	}

	printf("all blocks passed = %lu (1023 means yes)\n", flags);
	return (int)(flags + 128);
}
