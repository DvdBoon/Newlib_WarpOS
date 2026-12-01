/* libpng 1.6.59 test for the native-hunk gcc/ld WarpOS route.
 *
 * Everything runs from memory - no files - so this is independent of
 * upstream's pngtest, which does the file-based check.  The vectors are
 * upstream's own contrib/pngsuite images, one per colour type, with the
 * expected IHDR fields parsed from the files themselves.
 *
 * Blocks 5 and 6 drive exactly the transform chains libSDL_image.a and
 * libfreetype.a call, since those are the two archives under /gg that
 * link libpng and they must keep working across this upgrade.
 *
 * Returns the bitmask + 128, so the Shell RC is 1151 on a full pass.
 */

#include <stdio.h>
#include <string.h>
#include <setjmp.h>
#include <png.h>
#include <zlib.h>

#include "pngsuite_vec.h"

#define BIT(n) (1UL << (n))

#define MAXW 64
#define MAXH 64
#define OUTSZ 65536

static unsigned char pix[MAXH][MAXW * 4];
static png_bytep rows[MAXH];
static unsigned char outbuf[OUTSZ];
static unsigned char srcpix[MAXH][MAXW * 4];

/* ---- memory reader ---- */
struct membuf {
	const unsigned char *data;
	unsigned long len, off;
};

static void mem_read(png_structp p, png_bytep dest, png_size_t n)
{
	struct membuf *m = (struct membuf *)png_get_io_ptr(p);

	if (m->off + n > m->len) {
		png_error(p, "read past end");
		return;
	}
	memcpy(dest, m->data + m->off, n);
	m->off += n;
}

/* ---- memory writer ---- */
struct outbuf_s {
	unsigned char *data;
	unsigned long cap, len;
};

static void mem_write(png_structp p, png_bytep src, png_size_t n)
{
	struct outbuf_s *o = (struct outbuf_s *)png_get_io_ptr(p);

	if (o->len + n > o->cap) {
		png_error(p, "write overflow");
		return;
	}
	memcpy(o->data + o->len, src, n);
	o->len += n;
}

static void mem_flush(png_structp p) { (void)p; }

/* ---- decode from memory; returns 0 on success ---- */
static int decode(const unsigned char *data, unsigned long len,
		  png_uint_32 *w, png_uint_32 *h, int *depth, int *ctype,
		  int *channels, unsigned long *rowbytes, int transforms)
{
	png_structp p;
	png_infop i;
	struct membuf m;
	png_uint_32 ww, hh;
	int dd, cc, interlace, comp, filt;
	unsigned long r;
	png_uint_32 y;

	m.data = data; m.len = len; m.off = 0;

	p = png_create_read_struct(PNG_LIBPNG_VER_STRING, NULL, NULL, NULL);
	if (!p)
		return 1;
	i = png_create_info_struct(p);
	if (!i) {
		png_destroy_read_struct(&p, NULL, NULL);
		return 2;
	}
	if (setjmp(png_jmpbuf(p))) {
		png_destroy_read_struct(&p, &i, NULL);
		return 3;
	}
	png_set_read_fn(p, &m, mem_read);
	png_read_info(p, i);
	png_get_IHDR(p, i, &ww, &hh, &dd, &cc, &interlace, &comp, &filt);

	if (transforms) {
		/* the chains SDL_image and freetype use */
		if (cc == PNG_COLOR_TYPE_PALETTE)
			png_set_palette_to_rgb(p);
		if (cc == PNG_COLOR_TYPE_GRAY && dd < 8)
			png_set_expand_gray_1_2_4_to_8(p);
		if (png_get_valid(p, i, PNG_INFO_tRNS))
			png_set_tRNS_to_alpha(p);
		if (dd == 16)
			png_set_strip_16(p);
		png_set_gray_to_rgb(p);
		png_set_filler(p, 0xff, PNG_FILLER_AFTER);
		png_set_packing(p);
		if (interlace != PNG_INTERLACE_NONE)
			png_set_interlace_handling(p);
		png_read_update_info(p, i);
	}

	r = png_get_rowbytes(p, i);
	if (r > MAXW * 4 || hh > MAXH) {
		png_destroy_read_struct(&p, &i, NULL);
		return 4;
	}
	for (y = 0; y < hh; y++)
		rows[y] = pix[y];
	png_read_image(p, rows);
	png_read_end(p, NULL);

	*w = ww; *h = hh; *depth = dd; *ctype = cc;
	*channels = png_get_channels(p, i);
	*rowbytes = r;
	png_destroy_read_struct(&p, &i, NULL);
	return 0;
}

/* ---- encode RGBA from srcpix into outbuf; returns 0 on success ---- */
static int encode(unsigned long w, unsigned long h, int level, int interlace,
		  unsigned long *produced)
{
	png_structp p;
	png_infop i;
	struct outbuf_s o;
	unsigned long y;

	o.data = outbuf; o.cap = OUTSZ; o.len = 0;

	p = png_create_write_struct(PNG_LIBPNG_VER_STRING, NULL, NULL, NULL);
	if (!p)
		return 1;
	i = png_create_info_struct(p);
	if (!i) {
		png_destroy_write_struct(&p, NULL);
		return 2;
	}
	if (setjmp(png_jmpbuf(p))) {
		png_destroy_write_struct(&p, &i);
		return 3;
	}
	png_set_write_fn(p, &o, mem_write, mem_flush);
	png_set_compression_level(p, level);
	png_set_IHDR(p, i, (png_uint_32)w, (png_uint_32)h, 8,
		     PNG_COLOR_TYPE_RGB_ALPHA, interlace,
		     PNG_COMPRESSION_TYPE_DEFAULT, PNG_FILTER_TYPE_DEFAULT);
	png_write_info(p, i);
	for (y = 0; y < h; y++)
		rows[y] = srcpix[y];
	png_write_image(p, rows);
	png_write_end(p, NULL);
	png_destroy_write_struct(&p, &i);
	*produced = o.len;
	return 0;
}

static void fill_src(unsigned long w, unsigned long h)
{
	unsigned long x, y;

	for (y = 0; y < h; y++)
		for (x = 0; x < w; x++) {
			srcpix[y][x * 4 + 0] = (unsigned char)(x * 4);
			srcpix[y][x * 4 + 1] = (unsigned char)(y * 4);
			srcpix[y][x * 4 + 2] = (unsigned char)((x ^ y) * 3);
			srcpix[y][x * 4 + 3] = (unsigned char)(255 - (x & 63));
		}
}

int main(void)
{
	unsigned long flags = 0;

	printf("libpng test  header %s, runtime %lu\n",
	       PNG_LIBPNG_VER_STRING, (unsigned long)png_access_version_number());

	/* --- 1. version agreement --- */
	{
		unsigned long rt = png_access_version_number();
		int ok = (rt == 10659UL) && !strcmp(PNG_LIBPNG_VER_STRING, "1.6.59");

		printf("version    runtime=%lu header=\"%s\"  %s\n",
		       rt, PNG_LIBPNG_VER_STRING, ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(0);
	}

	/* --- 2. signatures: all accepted, a damaged one rejected --- */
	{
		unsigned int k;
		int good = 0, bad = 0;

		for (k = 0; k < PNG_VEC_COUNT; k++)
			if (png_sig_cmp((png_const_bytep)png_vecs[k].data, 0, 8) == 0)
				good++;
		{
			unsigned char sig[8];

			memcpy(sig, png_vecs[0].data, 8);
			sig[1] ^= 0xFF;
			if (png_sig_cmp(sig, 0, 8) != 0)
				bad = 1;
		}
		{
			int ok = (good == (int)PNG_VEC_COUNT) && bad;

			printf("signature  accepted %d of %u, rejected damaged: %d  %s\n",
			       good, PNG_VEC_COUNT, bad, ok ? "ok" : "WRONG");
			if (ok)
				flags |= BIT(1);
		}
	}

	/* --- 3. the embedded vectors still carry their own CRCs --- */
	{
		unsigned int k;
		int ok = 1;

		for (k = 0; k < PNG_VEC_COUNT; k++) {
			unsigned long c = crc32(0L, png_vecs[k].data,
						png_vecs[k].len);

			if (c != png_vecs[k].crc) {
				printf("    %s crc %08lx want %08lx\n",
				       png_vecs[k].name, c, png_vecs[k].crc);
				ok = 0;
			}
		}
		printf("vectors    %u embedded images, crc32 all match: %d  %s\n",
		       PNG_VEC_COUNT, ok, ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(2);
	}

	/* --- 4. decode each, IHDR must match what the file says --- */
	{
		unsigned int k;
		int ok = 1;

		for (k = 0; k < PNG_VEC_COUNT; k++) {
			png_uint_32 w, h;
			int d, c, ch;
			unsigned long rb;
			int r = decode(png_vecs[k].data, png_vecs[k].len,
				       &w, &h, &d, &c, &ch, &rb, 0);

			if (r != 0 || w != png_vecs[k].width
			    || h != png_vecs[k].height
			    || d != png_vecs[k].depth
			    || c != png_vecs[k].ctype) {
				printf("    %s rc=%d %lux%lu d=%d c=%d (want %lux%lu d=%d c=%d)\n",
				       png_vecs[k].name, r,
				       (unsigned long)w, (unsigned long)h, d, c,
				       png_vecs[k].width, png_vecs[k].height,
				       png_vecs[k].depth, png_vecs[k].ctype);
				ok = 0;
			}
		}
		printf("decode     all %u images match their IHDR: %d  %s\n",
		       PNG_VEC_COUNT, ok, ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(3);
	}

	/* --- 5. palette image through the SDL_image transform chain --- */
	{
		png_uint_32 w, h;
		int d, c, ch;
		unsigned long rb;
		int r = decode(png_vecs[3].data, png_vecs[3].len,
			       &w, &h, &d, &c, &ch, &rb, 1);
		int ok = (r == 0) && (ch == 4) && (rb == 32 * 4)
		      && (c == PNG_COLOR_TYPE_PALETTE);

		printf("palette    %s rc=%d channels=%d rowbytes=%lu  %s\n",
		       png_vecs[3].name, r, ch, rb, ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(4);
	}

	/* --- 6. 1-bit grey through the freetype transform chain --- */
	{
		png_uint_32 w, h;
		int d, c, ch;
		unsigned long rb;
		int r = decode(png_vecs[0].data, png_vecs[0].len,
			       &w, &h, &d, &c, &ch, &rb, 1);
		int ok = (r == 0) && (ch == 4) && (rb == 32 * 4) && (d == 1);

		printf("grey1bit   %s rc=%d depth=%d channels=%d rowbytes=%lu  %s\n",
		       png_vecs[0].name, r, d, ch, rb, ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(5);
	}

	/* --- 7. write then read, non-interlaced, pixels must survive --- */
	{
		unsigned long produced = 0;
		png_uint_32 w, h;
		int d, c, ch, r2;
		unsigned long rb;
		int r;
		int ok = 0;

		fill_src(64, 64);		/* fill BEFORE encoding it */
		r = encode(64, 64, 6, PNG_INTERLACE_NONE, &produced);

		if (r == 0) {
			fill_src(64, 64);	/* re-fill: decode reuses rows */
			r2 = decode(outbuf, produced, &w, &h, &d, &c, &ch, &rb, 0);
			if (r2 == 0 && w == 64 && h == 64 && ch == 4
			    && rb == 64 * 4) {
				unsigned long y;

				ok = 1;
				for (y = 0; y < 64; y++)
					if (memcmp(pix[y], srcpix[y], 64 * 4)) {
						ok = 0;
						break;
					}
			}
			printf("roundtrip  %lu bytes, %lux%lu ch=%d, pixels match: %d  %s\n",
			       produced, (unsigned long)w, (unsigned long)h, ch,
			       ok, ok ? "ok" : "WRONG");
		} else {
			printf("roundtrip  encode rc=%d  WRONG\n", r);
		}
		if (ok)
			flags |= BIT(6);
	}

	/* --- 8. the same, interlaced (Adam7) --- */
	{
		unsigned long produced = 0;
		png_uint_32 w, h;
		int d, c, ch;
		unsigned long rb;
		int ok = 0;
		int r;

		fill_src(64, 64);
		r = encode(64, 64, 6, PNG_INTERLACE_ADAM7, &produced);
		if (r == 0) {
			fill_src(64, 64);
			if (decode(outbuf, produced, &w, &h, &d, &c, &ch, &rb, 0) == 0
			    && w == 64 && h == 64) {
				unsigned long y;

				ok = 1;
				for (y = 0; y < 64; y++)
					if (memcmp(pix[y], srcpix[y], 64 * 4)) {
						ok = 0;
						break;
					}
			}
		}
		printf("interlace  %lu bytes, pixels match: %d  %s\n",
		       produced, ok, ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(7);
	}

	/* --- 9. every compression level must round trip --- */
	{
		int level;
		int ok = 1;
		unsigned long smallest = 0, largest = 0;

		for (level = 0; level <= 9; level++) {
			unsigned long produced = 0;
			png_uint_32 w, h;
			int d, c, ch;
			unsigned long rb, y;

			fill_src(32, 32);
			if (encode(32, 32, level, PNG_INTERLACE_NONE, &produced)) {
				ok = 0;
				break;
			}
			if (level == 0 || produced < smallest)
				smallest = produced;
			if (produced > largest)
				largest = produced;
			fill_src(32, 32);
			if (decode(outbuf, produced, &w, &h, &d, &c, &ch, &rb, 0)) {
				ok = 0;
				break;
			}
			for (y = 0; y < 32; y++)
				if (memcmp(pix[y], srcpix[y], 32 * 4)) {
					ok = 0;
					break;
				}
			if (!ok)
				break;
		}
		printf("levels     0-9 all round trip, %lu..%lu bytes  %s\n",
		       smallest, largest, ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(8);
	}

	/* --- 10. corrupt data must reach the error path, not crash --- */
	{
		static unsigned char broken[2048];
		png_uint_32 w, h;
		int d, c, ch;
		unsigned long rb;
		int r;
		int ok;

		memcpy(broken, png_vecs[5].data, png_vecs[5].len);
		/* damage the IDAT payload, leaving signature and IHDR intact */
		broken[60] ^= 0xFF;
		broken[70] ^= 0xFF;
		broken[80] ^= 0xFF;
		r = decode(broken, png_vecs[5].len, &w, &h, &d, &c, &ch, &rb, 0);
		ok = (r != 0);
		printf("corrupt    decode rc=%d (wanted non-zero)  %s\n",
		       r, ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(9);
	}

	printf("all blocks passed = %lu (1023 means yes)\n", flags);
	return (int)(flags + 128);
}
