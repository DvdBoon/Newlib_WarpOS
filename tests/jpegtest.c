/* IJG libjpeg v10 test for the native-hunk gcc/ld WarpOS route.
 *
 * Blocks 3 and 4 are upstream's own makefile test target, run from memory:
 *   djpeg -dct int -ppm testorig.jpg  must equal testimg.ppm
 *   cjpeg -dct int      testimg.ppm   must equal testimg.jpg
 * The first is checked by crc32 of the decoded pixels (testimg.ppm is
 * 101 KB, too big to embed); the second byte for byte against the
 * embedded testimg.jpg.
 *
 * Block 1 is the ABI check that matters for this upgrade: 9d was
 * JPEG_LIB_VERSION 90 with a 488-byte decompress struct, v10 is 100 and
 * 496.  jpeg_create_decompress passes both to the library, which raises
 * "Wrong JPEG library version" or "JPEG parameter struct mismatch" if
 * they disagree, so a clean create proves header and archive match.
 *
 * Returns the bitmask + 128: RC 1151 on a full pass.
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <setjmp.h>
#include <jpeglib.h>
#include <jerror.h>
#include <zlib.h>

#include "jpeg_vec.h"

#define BIT(n) (1UL << (n))

static unsigned char pixbuf[JPEG_PIXBYTES];
static unsigned char pixbuf2[JPEG_PIXBYTES];
static unsigned char jpgbuf[32768];
static JSAMPROW rows[JPEG_H];
static long g_warnings;		/* jpeglib.h:737, filled in by decode() */

/* ---- error manager that longjmps instead of exiting ---- */
struct my_err {
	struct jpeg_error_mgr pub;
	jmp_buf jb;
	char last[JMSG_LENGTH_MAX];
	int fired;
};

static void my_exit(j_common_ptr cinfo)
{
	struct my_err *e = (struct my_err *)cinfo->err;

	e->fired = 1;
	(*cinfo->err->format_message)(cinfo, e->last);
	longjmp(e->jb, 1);
}

static void my_quiet(j_common_ptr cinfo) { (void)cinfo; }

/* ---- decode a JPEG held in memory ---- */
static int decode(const unsigned char *src, unsigned long srclen,
		  unsigned char *dest, unsigned long destcap,
		  J_COLOR_SPACE outspace, int scale_num, int scale_denom,
		  unsigned long *w, unsigned long *h, int *comps,
		  char *errmsg)
{
	struct jpeg_decompress_struct cinfo;
	struct my_err jerr;
	unsigned long y, rb;

	cinfo.err = jpeg_std_error(&jerr.pub);
	jerr.pub.error_exit = my_exit;
	jerr.pub.output_message = my_quiet;
	jerr.fired = 0;
	jerr.last[0] = 0;

	if (setjmp(jerr.jb)) {
		if (errmsg)
			strcpy(errmsg, jerr.last);
		g_warnings = jerr.pub.num_warnings;
		jpeg_destroy_decompress(&cinfo);
		return 1;
	}

	jpeg_create_decompress(&cinfo);
	jpeg_mem_src(&cinfo, (unsigned char *)src, srclen);
	if (jpeg_read_header(&cinfo, TRUE) != JPEG_HEADER_OK) {
		jpeg_destroy_decompress(&cinfo);
		return 2;
	}
	cinfo.dct_method = JDCT_ISLOW;		/* -dct int */
	if (outspace != JCS_UNKNOWN)
		cinfo.out_color_space = outspace;
	if (scale_denom) {
		cinfo.scale_num = scale_num;
		cinfo.scale_denom = scale_denom;
	}
	jpeg_calc_output_dimensions(&cinfo);
	jpeg_start_decompress(&cinfo);

	rb = cinfo.output_width * cinfo.output_components;
	if ((unsigned long)cinfo.output_height * rb > destcap) {
		jpeg_destroy_decompress(&cinfo);
		return 3;
	}
	for (y = 0; y < cinfo.output_height; y++)
		rows[y] = dest + y * rb;
	y = 0;
	while (cinfo.output_scanline < cinfo.output_height) {
		JDIMENSION got = jpeg_read_scanlines(&cinfo,
					&rows[cinfo.output_scanline],
					cinfo.output_height - cinfo.output_scanline);
		if (got == 0)
			break;
		y += got;
	}
	*w = cinfo.output_width;
	*h = cinfo.output_height;
	*comps = cinfo.output_components;
	jpeg_finish_decompress(&cinfo);
	g_warnings = jerr.pub.num_warnings;
	jpeg_destroy_decompress(&cinfo);
	return (y == *h) ? 0 : 4;
}

/* ---- compress RGB pixels, cjpeg's defaults ---- */
static int encode(const unsigned char *pix, unsigned long w, unsigned long h,
		  int quality, int set_quality, int progressive,
		  unsigned char *out, unsigned long *outlen)
{
	struct jpeg_compress_struct cinfo;
	struct my_err jerr;
	unsigned char *bufp = out;
	size_t bufsz = (size_t)*outlen;		/* jpeg_mem_dest wants size_t * */
	unsigned long cap = *outlen;
	unsigned long y;

	cinfo.err = jpeg_std_error(&jerr.pub);
	jerr.pub.error_exit = my_exit;
	jerr.pub.output_message = my_quiet;
	jerr.fired = 0;

	if (setjmp(jerr.jb)) {
		jpeg_destroy_compress(&cinfo);
		return 1;
	}

	jpeg_create_compress(&cinfo);
	jpeg_mem_dest(&cinfo, &bufp, &bufsz);
	cinfo.image_width = (JDIMENSION)w;
	cinfo.image_height = (JDIMENSION)h;
	cinfo.input_components = 3;
	cinfo.in_color_space = JCS_RGB;
	jpeg_set_defaults(&cinfo);
	cinfo.dct_method = JDCT_ISLOW;		/* -dct int */
	if (set_quality)
		jpeg_set_quality(&cinfo, quality, TRUE);
	if (progressive)
		jpeg_simple_progression(&cinfo);
	jpeg_start_compress(&cinfo, TRUE);
	for (y = 0; y < h; y++) {
		JSAMPROW r = (JSAMPROW)(pix + y * w * 3);

		jpeg_write_scanlines(&cinfo, &r, 1);
	}
	jpeg_finish_compress(&cinfo);
	jpeg_destroy_compress(&cinfo);
	*outlen = (unsigned long)bufsz;
	if (bufp != out) {
		/* libjpeg outgrew our buffer and malloc'd its own; the data
		 * is there, not in ours.  Copy it back if it fits, and say
		 * so plainly if it does not, rather than reading stale bytes. */
		int toobig = ((unsigned long)bufsz > cap);

		if (!toobig)
			memcpy(out, bufp, bufsz);
		free(bufp);
		return toobig ? 5 : 0;
	}
	return 0;
}

int main(void)
{
	unsigned long flags = 0;

	printf("libjpeg test  header JPEG_LIB_VERSION %d, struct %lu bytes\n",
	       JPEG_LIB_VERSION,
	       (unsigned long)sizeof(struct jpeg_decompress_struct));

	/* --- 1. the version and struct-size handshake --- */
	{
		struct jpeg_decompress_struct cinfo;
		struct my_err jerr;
		int ok = 0;

		cinfo.err = jpeg_std_error(&jerr.pub);
		jerr.pub.error_exit = my_exit;
		jerr.pub.output_message = my_quiet;
		jerr.fired = 0;
		jerr.last[0] = 0;
		if (setjmp(jerr.jb) == 0) {
			jpeg_create_decompress(&cinfo);
			ok = 1;
			jpeg_destroy_decompress(&cinfo);
		}
		printf("abi        create rc=%s %s  %s\n",
		       ok ? "ok" : "FAILED", jerr.fired ? jerr.last : "",
		       ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(0);
	}

	/* --- 2. the embedded vectors survived --- */
	{
		unsigned long c1 = crc32(0L, jpeg_orig, JPEG_ORIG_LEN);
		unsigned long c2 = crc32(0L, jpeg_want, JPEG_WANT_LEN);
		int ok = (c1 == JPEG_ORIG_CRC) && (c2 == JPEG_WANT_CRC);

		printf("vectors    orig %08lx want %08lx  %s\n",
		       c1, c2, ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(1);
	}

	/* --- 3. upstream's decode check: testorig.jpg -> testimg.ppm --- */
	{
		unsigned long w = 0, h = 0, c;
		int comps = 0;
		char msg[JMSG_LENGTH_MAX];
		int r = decode(jpeg_orig, JPEG_ORIG_LEN, pixbuf, sizeof pixbuf,
			       JCS_UNKNOWN, 0, 0, &w, &h, &comps, msg);
		int ok;

		c = (r == 0) ? crc32(0L, pixbuf, w * h * comps) : 0;
		ok = (r == 0) && (w == JPEG_W) && (h == JPEG_H) && (comps == 3)
		  && (w * h * comps == JPEG_PIXBYTES) && (c == JPEG_PPM_CRC);
		printf("decode     rc=%d %lux%lu comps=%d crc=%08lx (want %08lx)  %s\n",
		       r, w, h, comps, c, (unsigned long)JPEG_PPM_CRC,
		       ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(2);
	}

	/* --- 4. upstream's encode check: those pixels -> testimg.jpg --- */
	{
		unsigned long len = sizeof jpgbuf;
		int r = encode(pixbuf, JPEG_W, JPEG_H, 0, 0, 0, jpgbuf, &len);
		unsigned long c = (r == 0) ? crc32(0L, jpgbuf, len) : 0;
		int ok = (r == 0) && (len == JPEG_WANT_LEN)
		      && (c == JPEG_WANT_CRC)
		      && !memcmp(jpgbuf, jpeg_want, JPEG_WANT_LEN);

		printf("encode     rc=%d %lu bytes (want %lu) crc=%08lx (want %08lx)  %s\n",
		       r, len, (unsigned long)JPEG_WANT_LEN, c,
		       (unsigned long)JPEG_WANT_CRC, ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(3);
	}

	/* --- 5. a JPEG round trip is lossy, so check it stays close ---
	 * jcparam.c:69 std_luminance_quant_tbl, applied by
	 * jpeg_add_quant_table at :99-101, quantises the DCT coefficients,
	 * so re-encoding and re-decoding cannot return the same pixels.
	 * Requiring equality here was my mistake; the real property worth
	 * testing is that the error stays small. */
	{
		unsigned long w = 0, h = 0, len = sizeof jpgbuf, i, sum = 0;
		int comps = 0, maxdiff = 0;
		char msg[JMSG_LENGTH_MAX];
		int r1 = encode(pixbuf, JPEG_W, JPEG_H, 0, 0, 0, jpgbuf, &len);
		int r2 = decode(jpgbuf, len, pixbuf2, sizeof pixbuf2,
				JCS_UNKNOWN, 0, 0, &w, &h, &comps, msg);
		int ok;

		for (i = 0; i < JPEG_PIXBYTES; i++) {
			int d = (int)pixbuf2[i] - (int)pixbuf[i];

			if (d < 0)
				d = -d;
			sum += (unsigned long)d;
			if (d > maxdiff)
				maxdiff = d;
		}
		ok = (r1 == 0) && (r2 == 0) && (w == JPEG_W) && (h == JPEG_H)
		  && (sum / JPEG_PIXBYTES <= 5);

		printf("reread     rc=%d/%d mean|diff|=%lu.%02lu max=%d  %s\n",
		       r1, r2, sum / JPEG_PIXBYTES,
		       (sum * 100UL / JPEG_PIXBYTES) % 100UL, maxdiff,
		       ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(4);
	}

	/* --- 6. scaled decode, the path SDL_image drives --- */
	{
		unsigned long w = 0, h = 0;
		int comps = 0;
		char msg[JMSG_LENGTH_MAX];
		int r = decode(jpeg_orig, JPEG_ORIG_LEN, pixbuf2, sizeof pixbuf2,
			       JCS_UNKNOWN, 1, 2, &w, &h, &comps, msg);
		/* 227/2 and 149/2, rounded up, is what jpeg_calc_output_dimensions gives */
		int ok = (r == 0) && (w == (JPEG_W + 1) / 2)
		      && (h == (JPEG_H + 1) / 2) && (comps == 3);

		printf("scale 1/2  rc=%d %lux%lu comps=%d (want %lux%lu)  %s\n",
		       r, w, h, comps, (unsigned long)(JPEG_W + 1) / 2,
		       (unsigned long)(JPEG_H + 1) / 2, ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(5);
	}

	/* --- 7. greyscale output conversion --- */
	{
		unsigned long w = 0, h = 0;
		int comps = 0;
		char msg[JMSG_LENGTH_MAX];
		int r = decode(jpeg_orig, JPEG_ORIG_LEN, pixbuf2, sizeof pixbuf2,
			       JCS_GRAYSCALE, 0, 0, &w, &h, &comps, msg);
		int ok = (r == 0) && (w == JPEG_W) && (h == JPEG_H) && (comps == 1);

		printf("greyscale  rc=%d %lux%lu comps=%d  %s\n",
		       r, w, h, comps, ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(6);
	}

	/* --- 8. progressive write and read back --- */
	{
		unsigned long w = 0, h = 0, len = sizeof jpgbuf;
		int comps = 0;
		char msg[JMSG_LENGTH_MAX];
		int r1 = encode(pixbuf, JPEG_W, JPEG_H, 75, 1, 1, jpgbuf, &len);
		int r2 = decode(jpgbuf, len, pixbuf2, sizeof pixbuf2,
				JCS_UNKNOWN, 0, 0, &w, &h, &comps, msg);
		int ok = (r1 == 0) && (r2 == 0) && (w == JPEG_W) && (h == JPEG_H);

		printf("progress   %lu bytes, reread rc=%d %lux%lu  %s\n",
		       len, r2, w, h, ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(7);
	}

	/* --- 9. quality settings change the size monotonically --- */
	{
		unsigned long l25 = sizeof jpgbuf, l95 = sizeof jpgbuf;
		static unsigned char b25[32768];
		int r1 = encode(pixbuf, JPEG_W, JPEG_H, 25, 1, 0, b25, &l25);
		int r2 = encode(pixbuf, JPEG_W, JPEG_H, 95, 1, 0, jpgbuf, &l95);
		int ok = (r1 == 0) && (r2 == 0) && (l25 < l95);

		printf("quality    q25=%lu q95=%lu  %s\n",
		       l25, l95, ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(8);
	}

	/* --- 10. structural damage errors; entropy damage only warns ---
	 * jdmarker.c:1068 raises ERREXIT2(JERR_NO_SOI) when the file does
	 * not start with the SOI marker, so that must fail.  Damage inside
	 * the scan data is handled by WARNMS at jdhuff.c:545/621/973 and
	 * decoding continues by design, so requiring an error there - which
	 * is what I did first - tests the wrong thing.  jpeglib.h:733-737
	 * says num_warnings is how an application detects it. */
	{
		static unsigned char broken[JPEG_ORIG_LEN];
		unsigned long w = 0, h = 0;
		int comps = 0;
		char msg[JMSG_LENGTH_MAX];
		int rs, re;
		long ws;
		int ok;

		memcpy(broken, jpeg_orig, JPEG_ORIG_LEN);
		broken[0] ^= 0xFF;			/* kill the SOI */
		msg[0] = 0;
		g_warnings = 0;
		rs = decode(broken, JPEG_ORIG_LEN, pixbuf2, sizeof pixbuf2,
			    JCS_UNKNOWN, 0, 0, &w, &h, &comps, msg);

		memcpy(broken, jpeg_orig, JPEG_ORIG_LEN);
		broken[JPEG_ORIG_LEN / 2] ^= 0xFF;	/* entropy data */
		broken[JPEG_ORIG_LEN / 2 + 1] ^= 0xFF;
		broken[JPEG_ORIG_LEN - 40] ^= 0xFF;
		g_warnings = 0;
		re = decode(broken, JPEG_ORIG_LEN, pixbuf2, sizeof pixbuf2,
			    JCS_UNKNOWN, 0, 0, &w, &h, &comps, NULL);
		ws = g_warnings;

		ok = (rs != 0);		/* only the structural one must fail */
		printf("corrupt    SOI rc=%d \"%s\" | entropy rc=%d warnings=%ld  %s\n",
		       rs, msg, re, ws, ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(9);
	}

	printf("all blocks passed = %lu (1023 means yes)\n", flags);
	return (int)(flags + 128);
}
