/* zlib 1.4 test for the native-hunk gcc/ld WarpOS route.
 *
 * Ten blocks, each printed as it finishes so a fault late on still leaves
 * the earlier lines on screen.  Returns the bitmask + 128, so the Shell RC
 * is 1151 when everything passes.
 *
 * The gz* blocks write to PROGDIR:, never RAM:.
 */

#include <stdio.h>
#include <string.h>
#include <zlib.h>

#define BIT(n) (1UL << (n))

#define RAWSZ	65536
#define COMPSZ	80000

static unsigned char raw[RAWSZ];
static unsigned char comp[COMPSZ];
static unsigned char back[RAWSZ + 16];

#define GZPATH "PROGDIR:ztest.gz"

/* Deterministic, compressible but not trivially so. */
static void fill_raw(void)
{
	static const char *words[] = {
		"deflate ", "inflate ", "warpos ", "powerpc ", "hunk ",
		"absolute ", "symbol ", "relocatable "
	};
	unsigned long i = 0;
	unsigned long n = 0;

	while (i < RAWSZ) {
		const char *w = words[n % 8];
		unsigned long l = strlen(w);

		if (i + l >= RAWSZ)
			break;
		memcpy(raw + i, w, l);
		i += l;
		/* a byte that varies, so it is not pure repetition */
		raw[i - 1] = (unsigned char)('a' + (n % 23));
		n = n * 1103515245UL + 12345UL;
		n >>= 7;
		n ^= i;
	}
	while (i < RAWSZ)
		raw[i++] = (unsigned char)(i & 0xff);
}

int main(void)
{
	unsigned long flags = 0;

	fill_raw();

	printf("zlib test  compiled against ZLIB_VERSION %s\n", ZLIB_VERSION);

	/* --- 1. the library's own idea of its version --- */
	{
		const char *rt = zlibVersion();
		int ok = rt && !strcmp(rt, "1.4") && !strcmp(rt, ZLIB_VERSION);

		printf("version    zlibVersion()=\"%s\" header=\"%s\"  %s\n",
		       rt ? rt : "(null)", ZLIB_VERSION, ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(0);
	}

	/* --- 2. crc32 of "123456789" is 0xCBF43926 --- */
	{
		unsigned long c = crc32(0L, (const Bytef *)"123456789", 9);
		int ok = (c == 0xCBF43926UL);

		printf("crc32      %08lx (want cbf43926)  %s\n",
		       c, ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(1);
	}

	/* --- 3. adler32 of "123456789" is 0x091E01DE --- */
	{
		unsigned long a = adler32(1L, (const Bytef *)"123456789", 9);
		int ok = (a == 0x091E01DEUL);

		printf("adler32    %08lx (want 091e01de)  %s\n",
		       a, ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(2);
	}

	/* --- 4. compress / uncompress round trip --- */
	{
		uLongf clen = COMPSZ;
		uLongf blen = sizeof back;
		int r1 = compress(comp, &clen, raw, RAWSZ);
		int r2 = uncompress(back, &blen, comp, clen);
		int ok = (r1 == Z_OK) && (r2 == Z_OK)
		      && (blen == RAWSZ)
		      && !memcmp(back, raw, RAWSZ)
		      && (clen < RAWSZ);

		printf("roundtrip  %lu -> %lu -> %lu  rc=%d/%d  %s\n",
		       (unsigned long)RAWSZ, (unsigned long)clen,
		       (unsigned long)blen, r1, r2, ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(3);
	}

	/* --- 5. compress2: level 9 must not be larger than level 1 --- */
	{
		uLongf c1 = COMPSZ, c9 = COMPSZ;
		static unsigned char c1buf[COMPSZ];
		uLongf blen = sizeof back;
		int r1 = compress2(c1buf, &c1, raw, RAWSZ, 1);
		int r9 = compress2(comp,  &c9, raw, RAWSZ, 9);
		int r2 = uncompress(back, &blen, c1buf, c1);
		int ok = (r1 == Z_OK) && (r9 == Z_OK) && (r2 == Z_OK)
		      && (c9 <= c1) && (blen == RAWSZ)
		      && !memcmp(back, raw, RAWSZ);

		printf("levels     L1=%lu L9=%lu  L1 decodes=%d  %s\n",
		       (unsigned long)c1, (unsigned long)c9,
		       (int)(blen == RAWSZ), ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(4);
	}

	/* --- 6. the streaming API, fed in small chunks --- */
	{
		z_stream ds, is;
		uLong total_out = 0;
		int ok = 0;
		int rc;

		memset(&ds, 0, sizeof ds);
		if (deflateInit(&ds, Z_DEFAULT_COMPRESSION) == Z_OK) {
			unsigned long off = 0;

			ds.next_out  = comp;
			ds.avail_out = COMPSZ;
			while (off < RAWSZ) {
				uLong chunk = (RAWSZ - off > 1000) ? 1000 : RAWSZ - off;

				ds.next_in  = raw + off;
				ds.avail_in = chunk;
				rc = deflate(&ds, Z_NO_FLUSH);
				if (rc != Z_OK)
					break;
				off += chunk - ds.avail_in;
			}
			do {
				rc = deflate(&ds, Z_FINISH);
			} while (rc == Z_OK);
			total_out = ds.total_out;
			deflateEnd(&ds);

			memset(&is, 0, sizeof is);
			if (rc == Z_STREAM_END && inflateInit(&is) == Z_OK) {
				is.next_in   = comp;
				is.avail_in  = total_out;
				is.next_out  = back;
				is.avail_out = sizeof back;
				rc = inflate(&is, Z_FINISH);
				ok = (rc == Z_STREAM_END)
				  && (is.total_out == RAWSZ)
				  && !memcmp(back, raw, RAWSZ);
				inflateEnd(&is);
			}
		}
		printf("stream     deflated to %lu, inflate rc=%d  %s\n",
		       (unsigned long)total_out, rc, ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(5);
	}

	/* --- 7. compressBound / deflateBound are not undersized --- */
	{
		uLongf clen = COMPSZ;
		uLong bound = compressBound(RAWSZ);
		int r = compress(comp, &clen, raw, RAWSZ);
		int ok = (r == Z_OK) && (bound >= clen) && (bound < COMPSZ);

		printf("bounds     compressBound=%lu actual=%lu  %s\n",
		       (unsigned long)bound, (unsigned long)clen,
		       ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(6);
	}

	/* --- 8. corrupt input must be rejected, not crash --- */
	{
		uLongf clen = COMPSZ;
		uLongf blen = sizeof back;
		int r = compress(comp, &clen, raw, RAWSZ);
		int r2;

		/* flip bytes well inside the deflate data */
		comp[20] ^= 0xFF;
		comp[clen / 2] ^= 0xFF;
		comp[clen - 3] ^= 0xFF;
		r2 = uncompress(back, &blen, comp, clen);
		{
			int ok = (r == Z_OK) && (r2 != Z_OK);

			printf("corrupt    uncompress rc=%d (wanted non-zero)  %s\n",
			       r2, ok ? "ok" : "WRONG");
			if (ok)
				flags |= BIT(7);
		}
	}

	/* --- 9. gzwrite / gzread to a real file in PROGDIR: --- */
	{
		gzFile g;
		int ok = 0;
		int wrote = -1, readback = -1;

		g = gzopen(GZPATH, "wb9");
		if (!g) {
			printf("gzfile     gzopen(\"%s\",\"wb9\") failed  WRONG\n",
			       GZPATH);
		} else {
			wrote = gzwrite(g, raw, RAWSZ);
			gzclose(g);

			g = gzopen(GZPATH, "rb");
			if (!g) {
				printf("gzfile     reopen for read failed  WRONG\n");
			} else {
				readback = gzread(g, back, sizeof back);
				gzclose(g);
				ok = (wrote == RAWSZ) && (readback == RAWSZ)
				  && !memcmp(back, raw, RAWSZ);
				printf("gzfile     wrote=%d read=%d match=%d  %s\n",
				       wrote, readback,
				       (int)!memcmp(back, raw, RAWSZ),
				       ok ? "ok" : "WRONG");
			}
		}
		if (ok)
			flags |= BIT(8);
	}

	/* --- 10. gzseek / gztell on that file --- */
	{
		gzFile g = gzopen(GZPATH, "rb");
		int ok = 0;

		if (!g) {
			printf("gzseek     could not reopen  WRONG\n");
		} else {
			z_off_t pos, tell;
			int n;

			pos  = gzseek(g, 1000, SEEK_SET);
			tell = gztell(g);
			n    = gzread(g, back, 16);
			ok = (pos == 1000) && (tell == 1000) && (n == 16)
			  && !memcmp(back, raw + 1000, 16);
			printf("gzseek     seek=%ld tell=%ld read=%d match=%d  %s\n",
			       (long)pos, (long)tell, n,
			       (int)!memcmp(back, raw + 1000, 16),
			       ok ? "ok" : "WRONG");
			gzclose(g);
		}
		if (ok)
			flags |= BIT(9);
	}

	printf("all blocks passed = %lu (1023 means yes)\n", flags);
	return (int)(flags + 128);
}
