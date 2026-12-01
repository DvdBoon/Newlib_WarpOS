/* libmad 0.15.1b test for the native-hunk gcc/ld WarpOS route.
 *
 * The build uses FPM_PPC, whose fixed.h:354-424 is PowerPC inline assembly
 * (mullw, mulhw, addc, rotrwi, extrwi, insrwi).  That assembly is the real
 * risk in this port, and decoding silence would not exercise it, so blocks
 * 3 and 4 call mad_f_mul directly against values measured from a host build
 * using FPM_64BIT, the other "best accuracy" mode.
 *
 * Blocks 5-9 decode a hand-built 20-frame silent MP3 and compare against
 * what that same host build produced from it: 19 frames, 21888 samples,
 * 44100 Hz mono layer III, all-zero PCM, crc32 0x203f723c, 0 errors.
 *
 * Returns the bitmask + 128: RC 1151 on a full pass.
 */

#include <stdio.h>
#include <string.h>
#include <mad.h>

#include "mad_vec.h"

#define BIT(n) (1UL << (n))

/* indices 12, 14 and 15 of mad_mul_vec are products outside the
 * representable range (4.0*4.0 and the near-full-scale squares) */
#define IS_OVERFLOW(i) ((i) == 12 || (i) == 14 || (i) == 15)

static unsigned long crc, crctab[256];
static int crcinit;
static unsigned long d_frames, d_samples;
static int d_rate, d_chans, d_layer, d_errs;
static long d_min = 1L << 30, d_max = -(1L << 30);
static mad_timer_t d_timer;
static const unsigned char *in_ptr;
static unsigned long in_left;

static void crcbyte(unsigned char b)
{
	if (!crcinit) {
		unsigned long n, j, c;

		for (n = 0; n < 256; n++) {
			c = n;
			for (j = 0; j < 8; j++)
				c = (c & 1) ? 0xedb88320UL ^ (c >> 1) : c >> 1;
			crctab[n] = c;
		}
		crcinit = 1;
	}
	crc = crctab[(crc ^ b) & 0xff] ^ (crc >> 8);
}

static enum mad_flow inp(void *d, struct mad_stream *s)
{
	(void)d;
	if (!in_left)
		return MAD_FLOW_STOP;
	mad_stream_buffer(s, in_ptr, in_left);
	in_left = 0;
	return MAD_FLOW_CONTINUE;
}

static enum mad_flow outp(void *d, struct mad_header const *h,
			  struct mad_pcm *pcm)
{
	unsigned int i, c;

	(void)d;
	d_frames++;
	d_rate = pcm->samplerate;
	d_chans = pcm->channels;
	d_layer = h->layer;
	d_samples += pcm->length;
	mad_timer_add(&d_timer, h->duration);
	for (i = 0; i < pcm->length; i++)
		for (c = 0; c < pcm->channels; c++) {
			long v = pcm->samples[c][i];

			if (v < d_min) d_min = v;
			if (v > d_max) d_max = v;
			crcbyte((unsigned char)(v & 0xff));
			crcbyte((unsigned char)((v >> 8) & 0xff));
			crcbyte((unsigned char)((v >> 16) & 0xff));
			crcbyte((unsigned char)((v >> 24) & 0xff));
		}
	return MAD_FLOW_CONTINUE;
}

static enum mad_flow err(void *d, struct mad_stream *s, struct mad_frame *f)
{
	(void)d; (void)f; (void)s;
	d_errs++;
	return MAD_FLOW_CONTINUE;
}

static void decode(const unsigned char *data, unsigned long len)
{
	struct mad_decoder dec;

	crc = 0xffffffffUL;
	d_frames = d_samples = 0;
	d_rate = d_chans = d_layer = d_errs = 0;
	d_min = 1L << 30; d_max = -(1L << 30);
	mad_timer_reset(&d_timer);
	in_ptr = data; in_left = len;
	mad_decoder_init(&dec, NULL, inp, NULL, NULL, outp, err, NULL);
	mad_decoder_run(&dec, MAD_DECODER_MODE_SYNC);
	mad_decoder_finish(&dec);
	crc ^= 0xffffffffUL;
}

int main(void)
{
	unsigned long flags = 0;

	printf("libmad test  MAD_VERSION %s, MAD_F_FRACBITS %d\n",
	       MAD_VERSION, MAD_F_FRACBITS);

	/* --- 1. version --- */
	{
		int ok = strstr(MAD_VERSION, "0.15.1") != NULL;

		printf("version    \"%s\"  %s\n", MAD_VERSION, ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(0);
	}

	/* --- 2. the embedded stream survived --- */
	{
		unsigned long i;
		int ok;

		crc = 0xffffffffUL;
		for (i = 0; i < MP3_LEN; i++)
			crcbyte(mp3_data[i]);
		crc ^= 0xffffffffUL;
		ok = (crc == MP3_CRC);
		printf("stream     %lu bytes crc=%08lx (want %08lx)  %s\n",
		       (unsigned long)MP3_LEN, crc, (unsigned long)MP3_CRC,
		       ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(1);
	}

	/* --- 3. mad_f_mul, in-range operands: FPM_PPC assembly --- */
	{
		unsigned int i, n = 0, bad = 0;

		for (i = 0; i < MAD_MUL_COUNT; i++) {
			mad_fixed_t r;

			if (IS_OVERFLOW(i))
				continue;
			n++;
			r = mad_f_mul((mad_fixed_t)mad_mul_vec[i][0],
				      (mad_fixed_t)mad_mul_vec[i][1]);
			if ((long)r != mad_mul_vec[i][2]) {
				printf("    %2u: %ld * %ld = %ld, host says %ld\n",
				       i, mad_mul_vec[i][0], mad_mul_vec[i][1],
				       (long)r, mad_mul_vec[i][2]);
				bad++;
			}
		}
		printf("fpm        %u in-range cases, %u differ from the host  %s\n",
		       n, bad, bad ? "WRONG" : "ok");
		if (!bad)
			flags |= BIT(2);
	}

	/* --- 4. mad_f_mul, products outside the representable range --- */
	{
		unsigned int i, n = 0, bad = 0;

		for (i = 0; i < MAD_MUL_COUNT; i++) {
			mad_fixed_t r;

			if (!IS_OVERFLOW(i))
				continue;
			n++;
			r = mad_f_mul((mad_fixed_t)mad_mul_vec[i][0],
				      (mad_fixed_t)mad_mul_vec[i][1]);
			printf("    %2u: %ld * %ld = %ld, host says %ld%s\n",
			       i, mad_mul_vec[i][0], mad_mul_vec[i][1],
			       (long)r, mad_mul_vec[i][2],
			       ((long)r == mad_mul_vec[i][2]) ? "" : "   <-- differs");
			if ((long)r != mad_mul_vec[i][2])
				bad++;
		}
		printf("fpm ovf    %u overflow cases, %u differ  %s\n",
		       n, bad, bad ? "WRONG" : "ok");
		if (!bad)
			flags |= BIT(3);
	}

	/* --- decode once, then check the results in separate blocks --- */
	decode(mp3_data, MP3_LEN);

	/* --- 5. frame and sample counts --- */
	{
		int ok = (d_frames == MP3_FRAMES) && (d_samples == MP3_SAMPLES);

		printf("counts     frames=%lu (want %lu) samples=%lu (want %lu)  %s\n",
		       d_frames, (unsigned long)MP3_FRAMES,
		       d_samples, (unsigned long)MP3_SAMPLES, ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(4);
	}

	/* --- 6. format --- */
	{
		int ok = (d_rate == MP3_RATE) && (d_chans == MP3_CHANS)
		      && (d_layer == MP3_LAYER);

		printf("format     %d Hz, %d ch, layer %d  %s\n",
		       d_rate, d_chans, d_layer, ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(5);
	}

	/* --- 7. the PCM itself --- */
	{
		int ok = (crc == MP3_PCM_CRC) && (d_min == 0) && (d_max == 0);

		printf("pcm        crc=%08lx (want %08lx) min=%ld max=%ld  %s\n",
		       crc, (unsigned long)MP3_PCM_CRC, d_min, d_max,
		       ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(6);
	}

	/* --- 8. no decode errors --- */
	{
		int ok = (d_errs == 0);

		printf("errors     %d  %s\n", d_errs, ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(7);
	}

	/* --- 9. the timer agrees with the sample count --- */
	{
		long ms = mad_timer_count(d_timer, MAD_UNITS_MILLISECONDS);
		long want = (long)((MP3_SAMPLES * 1000UL) / MP3_RATE);
		int ok = (ms >= want - 2) && (ms <= want + 2);

		printf("timer      %ld ms (want about %ld)  %s\n",
		       ms, want, ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(8);
	}

	/* --- 10. a damaged stream must report errors, not crash --- */
	{
		static unsigned char broken[MP3_LEN];
		unsigned long i;
		int ok;

		memcpy(broken, mp3_data, MP3_LEN);
		/* break the sync word of every frame after the first */
		for (i = 417; i + 1 < MP3_LEN; i += 417)
			broken[i] = 0x00;
		decode(broken, MP3_LEN);
		ok = (d_errs > 0);
		printf("damaged    frames=%lu errors=%d  %s\n",
		       d_frames, d_errs, ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(9);
	}

	printf("all blocks passed = %lu (1023 means yes)\n", flags);
	return (int)(flags + 128);
}
