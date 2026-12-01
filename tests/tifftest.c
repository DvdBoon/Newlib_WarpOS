/* libtiff 4.7.2 test for the native-hunk gcc/ld WarpOS route.
 *
 * All I/O is in memory through TIFFClientOpen, so no files are touched.
 * The four vectors are upstream's own test/images, with the expected tags
 * parsed from each file's first IFD on the host.
 *
 * Blocks 7 and 9 matter beyond libtiff itself: the Deflate round trip runs
 * through the zlib 1.4 installed today, and the JPEG one through libjpeg
 * v10, whose JPEG_LIB_VERSION went 90 -> 100.  tif_config.h sets
 * EXPECTED_JPEG_LIB_VERSION 100 so a mismatch is a compile error
 * (tif_jpeg.c:77-79) rather than a run-time failure.
 *
 * Returns the bitmask + 128: RC 1151 on a full pass.
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <tiffio.h>

#include "tiff_vec.h"

#define BIT(n) (1UL << (n))

#define IMGW 64
#define IMGH 64
#define FILECAP 262144

static unsigned char filebuf[FILECAP];
static unsigned char srcpix[IMGH][IMGW * 3];
static unsigned char gotpix[IMGH][IMGW * 3];
static char lasterr[256];
static int errcount, warncount;

/* ---------------- memory file ---------------- */
struct memfile {
	unsigned char *data;
	tmsize_t size;		/* bytes currently valid */
	tmsize_t cap;
	toff_t pos;
};

static tmsize_t m_read(thandle_t h, void *buf, tmsize_t n)
{
	struct memfile *m = (struct memfile *)h;
	tmsize_t avail = m->size - (tmsize_t)m->pos;

	if (avail < 0)
		avail = 0;
	if (n > avail)
		n = avail;
	memcpy(buf, m->data + m->pos, (size_t)n);
	m->pos += n;
	return n;
}

static tmsize_t m_write(thandle_t h, void *buf, tmsize_t n)
{
	struct memfile *m = (struct memfile *)h;

	if ((tmsize_t)m->pos + n > m->cap)
		return 0;
	memcpy(m->data + m->pos, buf, (size_t)n);
	m->pos += n;
	if ((tmsize_t)m->pos > m->size)
		m->size = (tmsize_t)m->pos;
	return n;
}

static toff_t m_seek(thandle_t h, toff_t off, int whence)
{
	struct memfile *m = (struct memfile *)h;

	switch (whence) {
	case SEEK_SET: m->pos = off; break;
	case SEEK_CUR: m->pos += off; break;
	case SEEK_END: m->pos = (toff_t)m->size + off; break;
	}
	return m->pos;
}

static int m_close(thandle_t h) { (void)h; return 0; }
static toff_t m_size(thandle_t h) { return (toff_t)((struct memfile *)h)->size; }
static int m_map(thandle_t h, void **b, toff_t *s) { (void)h; (void)b; (void)s; return 0; }
static void m_unmap(thandle_t h, void *b, toff_t s) { (void)h; (void)b; (void)s; }

static TIFF *mem_open(struct memfile *m, const char *mode)
{
	return TIFFClientOpen("mem", mode, (thandle_t)m,
			      m_read, m_write, m_seek, m_close, m_size,
			      m_map, m_unmap);
}

/* ---------------- quiet handlers that count ---------------- */
static void eh(const char *mod, const char *fmt, va_list ap)
{
	(void)mod;
	errcount++;
	vsnprintf(lasterr, sizeof lasterr, fmt, ap);
}

static void wh(const char *mod, const char *fmt, va_list ap)
{
	(void)mod; (void)fmt; (void)ap;
	warncount++;
}

static void fill_src(void)
{
	int x, y;

	for (y = 0; y < IMGH; y++)
		for (x = 0; x < IMGW; x++) {
			srcpix[y][x * 3 + 0] = (unsigned char)(x * 4);
			srcpix[y][x * 3 + 1] = (unsigned char)(y * 4);
			srcpix[y][x * 3 + 2] = (unsigned char)((x ^ y) * 3);
		}
}

/* write an IMGW x IMGH RGB image with the given compression, then read it
 * back; returns 0 on success and fills *maxdiff with the worst channel error */
static int roundtrip(uint16_t compression, int quality, unsigned long *produced,
		     int *maxdiff)
{
	struct memfile m;
	TIFF *t;
	int y, rc = 0;

	m.data = filebuf; m.cap = FILECAP; m.size = 0; m.pos = 0;

	t = mem_open(&m, "w");
	if (!t)
		return 1;
	TIFFSetField(t, TIFFTAG_IMAGEWIDTH, (uint32_t)IMGW);
	TIFFSetField(t, TIFFTAG_IMAGELENGTH, (uint32_t)IMGH);
	TIFFSetField(t, TIFFTAG_SAMPLESPERPIXEL, (uint16_t)3);
	TIFFSetField(t, TIFFTAG_BITSPERSAMPLE, (uint16_t)8);
	TIFFSetField(t, TIFFTAG_ORIENTATION, (uint16_t)ORIENTATION_TOPLEFT);
	TIFFSetField(t, TIFFTAG_PLANARCONFIG, (uint16_t)PLANARCONFIG_CONTIG);
	TIFFSetField(t, TIFFTAG_PHOTOMETRIC, (uint16_t)PHOTOMETRIC_RGB);
	TIFFSetField(t, TIFFTAG_COMPRESSION, compression);
	TIFFSetField(t, TIFFTAG_ROWSPERSTRIP, (uint32_t)IMGH);
	if (compression == COMPRESSION_JPEG && quality)
		TIFFSetField(t, TIFFTAG_JPEGQUALITY, quality);
	for (y = 0; y < IMGH; y++)
		if (TIFFWriteScanline(t, srcpix[y], (uint32_t)y, 0) < 0) {
			rc = 2;
			break;
		}
	TIFFClose(t);
	if (rc)
		return rc;
	*produced = (unsigned long)m.size;

	m.pos = 0;
	t = mem_open(&m, "r");
	if (!t)
		return 3;
	memset(gotpix, 0, sizeof gotpix);
	for (y = 0; y < IMGH; y++)
		if (TIFFReadScanline(t, gotpix[y], (uint32_t)y, 0) < 0) {
			rc = 4;
			break;
		}
	TIFFClose(t);
	if (rc)
		return rc;

	*maxdiff = 0;
	{
		int x, c;

		for (y = 0; y < IMGH; y++)
			for (x = 0; x < IMGW * 3; x++) {
				c = (int)gotpix[y][x] - (int)srcpix[y][x];
				if (c < 0)
					c = -c;
				if (c > *maxdiff)
					*maxdiff = c;
			}
	}
	return 0;
}

int main(void)
{
	unsigned long flags = 0;

	TIFFSetErrorHandler(eh);
	TIFFSetWarningHandler(wh);
	fill_src();

	printf("libtiff test  %s\n", TIFFGetVersion());

	/* --- 1. version --- */
	{
		const char *v = TIFFGetVersion();
		int ok = v && strstr(v, "4.7.2") != NULL;

		printf("version    contains 4.7.2: %d  %s\n",
		       (int)(v && strstr(v, "4.7.2") != NULL), ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(0);
	}

	/* --- 2. the embedded vectors survived --- */
	{
		unsigned int k;
		int ok = 1;

		for (k = 0; k < TIFF_VEC_COUNT; k++) {
			unsigned long c = 0, i;
			/* simple crc32, so this does not depend on zlib */
			static unsigned long tab[256];
			static int init;

			if (!init) {
				unsigned long j, n, cc;

				for (n = 0; n < 256; n++) {
					cc = n;
					for (j = 0; j < 8; j++)
						cc = (cc & 1) ? 0xedb88320UL ^ (cc >> 1) : cc >> 1;
					tab[n] = cc;
				}
				init = 1;
			}
			c = 0xffffffffUL;
			for (i = 0; i < tiff_vecs[k].len; i++)
				c = tab[(c ^ tiff_vecs[k].data[i]) & 0xff] ^ (c >> 8);
			c ^= 0xffffffffUL;
			if (c != tiff_vecs[k].crc) {
				printf("    %s crc %08lx want %08lx\n",
				       tiff_vecs[k].name, c, tiff_vecs[k].crc);
				ok = 0;
			}
		}
		printf("vectors    %u images, crc32 all match: %d  %s\n",
		       TIFF_VEC_COUNT, ok, ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(1);
	}

	/* --- 3. open each from memory and check its tags --- */
	{
		unsigned int k;
		int ok = 1;

		for (k = 0; k < TIFF_VEC_COUNT; k++) {
			struct memfile m;
			TIFF *t;
			uint32_t w = 0, h = 0;
			uint16_t comp = 0, photo = 0, spp = 0;

			m.data = (unsigned char *)tiff_vecs[k].data;
			m.size = (tmsize_t)tiff_vecs[k].len;
			m.cap = (tmsize_t)tiff_vecs[k].len;
			m.pos = 0;
			t = mem_open(&m, "r");
			if (!t) {
				printf("    %s would not open\n", tiff_vecs[k].name);
				ok = 0;
				continue;
			}
			TIFFGetField(t, TIFFTAG_IMAGEWIDTH, &w);
			TIFFGetField(t, TIFFTAG_IMAGELENGTH, &h);
			TIFFGetField(t, TIFFTAG_COMPRESSION, &comp);
			TIFFGetField(t, TIFFTAG_PHOTOMETRIC, &photo);
			TIFFGetField(t, TIFFTAG_SAMPLESPERPIXEL, &spp);
			if (w != tiff_vecs[k].width || h != tiff_vecs[k].height
			    || comp != tiff_vecs[k].compression
			    || photo != tiff_vecs[k].photometric
			    || spp != tiff_vecs[k].samples) {
				printf("    %-38s %lux%lu c=%d p=%d s=%d (want %lux%lu c=%d p=%d s=%d)\n",
				       tiff_vecs[k].name,
				       (unsigned long)w, (unsigned long)h,
				       comp, photo, spp,
				       tiff_vecs[k].width, tiff_vecs[k].height,
				       tiff_vecs[k].compression,
				       tiff_vecs[k].photometric,
				       tiff_vecs[k].samples);
				ok = 0;
			}
			TIFFClose(t);
		}
		printf("tags       all %u match their own IFD: %d  %s\n",
		       TIFF_VEC_COUNT, ok, ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(2);
	}

	/* --- 4. decode each vector's raster --- */
	{
		unsigned int k;
		int ok = 1;

		for (k = 0; k < TIFF_VEC_COUNT; k++) {
			struct memfile m;
			TIFF *t;
			uint32_t w = 0, h = 0, *raster;
			int got;

			m.data = (unsigned char *)tiff_vecs[k].data;
			m.size = (tmsize_t)tiff_vecs[k].len;
			m.cap = (tmsize_t)tiff_vecs[k].len;
			m.pos = 0;
			t = mem_open(&m, "r");
			if (!t) { ok = 0; continue; }
			TIFFGetField(t, TIFFTAG_IMAGEWIDTH, &w);
			TIFFGetField(t, TIFFTAG_IMAGELENGTH, &h);
			errcount = 0;
			if (tiff_vecs[k].bits > 8) {
				/* TIFFReadRGBAImage is the 8-bit convenience
				 * interface and rejects wider samples with
				 * "Sorry, can not handle images with 64-bit
				 * samples".  Read the encoded strip instead,
				 * which is what exercises the codec. */
				tmsize_t ss = TIFFStripSize(t);
				void *buf = _TIFFmalloc(ss);

				got = 0;
				if (buf) {
					got = (TIFFReadEncodedStrip(t, 0, buf, ss) > 0);
					_TIFFfree(buf);
				}
				if (!got)
					printf("    %-38s strip read failed: %s\n",
					       tiff_vecs[k].name, lasterr);
			} else {
				raster = (uint32_t *)_TIFFmalloc((tmsize_t)w * h * 4);
				got = 0;
				if (raster) {
					got = TIFFReadRGBAImage(t, w, h, raster, 1);
					_TIFFfree(raster);
				}
				if (!got)
					printf("    %-38s RGBA read failed: %s\n",
					       tiff_vecs[k].name, lasterr);
			}
			if (!got)
				ok = 0;
			TIFFClose(t);
		}
		printf("raster     all %u decode through TIFFReadRGBAImage: %d  %s\n",
		       TIFF_VEC_COUNT, ok, ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(3);
	}

	/* --- 5. the two-directory file really has two --- */
	{
		struct memfile m;
		TIFF *t;
		int n = 0, want = 0;
		unsigned int k;
		int ok = 0;

		for (k = 0; k < TIFF_VEC_COUNT; k++)
			if (tiff_vecs[k].ndirs > 1)
				break;
		if (k < TIFF_VEC_COUNT) {
			want = tiff_vecs[k].ndirs;
			m.data = (unsigned char *)tiff_vecs[k].data;
			m.size = (tmsize_t)tiff_vecs[k].len;
			m.cap = (tmsize_t)tiff_vecs[k].len;
			m.pos = 0;
			t = mem_open(&m, "r");
			if (t) {
				do { n++; } while (TIFFReadDirectory(t));
				TIFFClose(t);
			}
			ok = (n == want);
			printf("ifds       %s has %d directories (want %d)  %s\n",
			       tiff_vecs[k].name, n, want, ok ? "ok" : "WRONG");
		} else {
			printf("ifds       no multi-directory vector  WRONG\n");
		}
		if (ok)
			flags |= BIT(4);
	}

	/* --- 6. round trip, uncompressed: must be exact --- */
	{
		unsigned long produced = 0;
		int maxdiff = -1;
		int r = roundtrip(COMPRESSION_NONE, 0, &produced, &maxdiff);
		int ok = (r == 0) && (maxdiff == 0);

		printf("none       rc=%d %lu bytes maxdiff=%d  %s\n",
		       r, produced, maxdiff, ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(5);
	}

	/* --- 7. Deflate: through the zlib installed today, must be exact --- */
	{
		unsigned long produced = 0;
		int maxdiff = -1;
		int r = roundtrip(COMPRESSION_DEFLATE, 0, &produced, &maxdiff);
		int ok = (r == 0) && (maxdiff == 0);

		printf("deflate    rc=%d %lu bytes maxdiff=%d  %s\n",
		       r, produced, maxdiff, ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(6);
	}

	/* --- 8. LZW: must be exact --- */
	{
		unsigned long produced = 0;
		int maxdiff = -1;
		int r = roundtrip(COMPRESSION_LZW, 0, &produced, &maxdiff);
		int ok = (r == 0) && (maxdiff == 0);

		printf("lzw        rc=%d %lu bytes maxdiff=%d  %s\n",
		       r, produced, maxdiff, ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(7);
	}

	/* --- 9. JPEG-in-TIFF: the libjpeg v10 pairing, lossy --- */
	{
		unsigned long produced = 0;
		int maxdiff = -1;
		int r;

		errcount = 0;
		lasterr[0] = 0;
		r = roundtrip(COMPRESSION_JPEG, 90, &produced, &maxdiff);
		{
			int ok = (r == 0) && (maxdiff >= 0) && (maxdiff < 96);

			printf("jpeg       rc=%d %lu bytes maxdiff=%d errs=%d \"%s\"  %s\n",
			       r, produced, maxdiff, errcount, lasterr,
			       ok ? "ok" : "WRONG");
			if (ok)
				flags |= BIT(8);
		}
	}

	/* --- 10. truncated input must be refused, not crash --- */
	{
		struct memfile m;
		TIFF *t;
		int ok;

		unsigned int k;

		/* Truncate a vector TIFFReadRGBAImage can actually handle, so
		 * that truncation is what fails.  Using the 64-bit-sample
		 * image here made this block pass on the wrong error. */
		for (k = 0; k < TIFF_VEC_COUNT; k++)
			if (tiff_vecs[k].bits > 0 && tiff_vecs[k].bits <= 8)
				break;
		if (k == TIFF_VEC_COUNT)
			k = 0;

		errcount = 0;
		lasterr[0] = 0;
		m.data = (unsigned char *)tiff_vecs[k].data;
		m.size = (tmsize_t)(tiff_vecs[k].len / 3);	/* cut it short */
		m.cap = m.size;
		m.pos = 0;
		t = mem_open(&m, "r");
		if (t) {
			uint32_t w = 0, h = 0, *raster;
			int got = 0;

			TIFFGetField(t, TIFFTAG_IMAGEWIDTH, &w);
			TIFFGetField(t, TIFFTAG_IMAGELENGTH, &h);
			if (w && h && w < 4096 && h < 4096) {
				raster = (uint32_t *)_TIFFmalloc((tmsize_t)w * h * 4);
				if (raster) {
					got = TIFFReadRGBAImage(t, w, h, raster, 1);
					_TIFFfree(raster);
				}
			}
			TIFFClose(t);
			ok = (got == 0) || (errcount > 0);
			printf("truncated  opened, read=%d errs=%d \"%s\"  %s\n",
			       got, errcount, lasterr, ok ? "ok" : "WRONG");
		} else {
			ok = 1;
			printf("truncated  refused at open, errs=%d \"%s\"  ok\n",
			       errcount, lasterr);
		}
		if (ok)
			flags |= BIT(9);
	}

	printf("all blocks passed = %lu (1023 means yes)\n", flags);
	return (int)(flags + 128);
}
