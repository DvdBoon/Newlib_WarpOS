/* locktime - what does the retargetable locking cost a single-threaded program?
 *
 * 51 members of the patched libcwos.a reference a __retarget lock, including
 * the per-character paths: fputc, putc, getc, fgetc, fread, fwrite.  So those
 * are timed, not just fprintf.
 *
 * Every RESULT line goes to stderr, which findfp.c:165 opens __SRW | __SNBF
 * (unbuffered), leaving stdout free to be redirected.  Block 6 freopens stdout
 * onto a file and runs the SAME format string block 4 gives fprintf, so the
 * only difference between the two is that printf also holds write_sem
 * (printf.c:62 and :71) while fprintf does not.
 *
 * An earlier version timed printf("") to the console.  That was unsound: the
 * compiler warned "zero-length gnu_printf format string", and console I/O
 * would not have been comparable with a buffered file anyway.
 *
 * Buffered writes mean these loops measure call overhead rather than disk.
 *
 * Link the SAME object three ways:
 *   1. installed archives   - locking off
 *   2. lockpatch archives   - locking on
 *   3. lockpatch + printf.c with the write_sem Obtain/Release removed
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/time.h>

#define PATH   "PROGDIR:locktime.out"
#define PATH2  "PROGDIR:locktime2.out"
#define NCHAR  200000
#define NLINE  20000
#define NBLK   20000
#define BLKSZ  16

static long elapsed_ms (struct timeval *a, struct timeval *b)
{
  return (b->tv_sec - a->tv_sec) * 1000L + (b->tv_usec - a->tv_usec) / 1000L;
}

static void report (const char *what, long n, long ms)
{
  fprintf(stderr, "%-26s x %7ld : %5ld ms", what, n, ms);
  if (ms > 0 && n > 0)
    fprintf(stderr, "   (%ld ns/call)", ms * 1000000L / n);
  fprintf(stderr, "\n");
}

int main(void)
{
  struct timeval t0, t1;
  FILE *fp;
  long  i;
  char  blk[BLKSZ];
  int   c;

  memset(blk, 'x', sizeof blk);

  fprintf(stderr, "locktime - cost of the stdio locking, single-threaded\n\n");

  /* ---- 1. fputc ---- */
  if (!(fp = fopen(PATH, "w"))) { fprintf(stderr, "STOP cannot open %s\n", PATH); return 1; }
  gettimeofday(&t0, NULL);
  for (i = 0; i < NCHAR; i++)
    fputc('x', fp);
  gettimeofday(&t1, NULL);
  report("1. fputc  -> file", NCHAR, elapsed_ms(&t0, &t1));
  fclose(fp);

  /* ---- 2. putc ---- */
  if (!(fp = fopen(PATH, "w"))) { fprintf(stderr, "STOP reopen\n"); return 1; }
  gettimeofday(&t0, NULL);
  for (i = 0; i < NCHAR; i++)
    putc('x', fp);
  gettimeofday(&t1, NULL);
  report("2. putc   -> file", NCHAR, elapsed_ms(&t0, &t1));
  fclose(fp);

  /* ---- 3. fwrite ---- */
  if (!(fp = fopen(PATH, "w"))) { fprintf(stderr, "STOP reopen\n"); return 1; }
  gettimeofday(&t0, NULL);
  for (i = 0; i < NBLK; i++)
    fwrite(blk, 1, sizeof blk, fp);
  gettimeofday(&t1, NULL);
  report("3. fwrite -> file", NBLK, elapsed_ms(&t0, &t1));
  fclose(fp);

  /* ---- 4. fprintf ---- */
  if (!(fp = fopen(PATH, "w"))) { fprintf(stderr, "STOP reopen\n"); return 1; }
  gettimeofday(&t0, NULL);
  for (i = 0; i < NLINE; i++)
    fprintf(fp, "line %ld\n", i);
  gettimeofday(&t1, NULL);
  report("4. fprintf -> file", NLINE, elapsed_ms(&t0, &t1));
  fclose(fp);

  /* ---- 5. getc, over what fwrite left ---- */
  if (!(fp = fopen(PATH, "w"))) { fprintf(stderr, "STOP reopen\n"); return 1; }
  for (i = 0; i < NBLK; i++)
    fwrite(blk, 1, sizeof blk, fp);
  fclose(fp);
  if (!(fp = fopen(PATH, "r"))) { fprintf(stderr, "STOP reopen for read\n"); return 1; }
  gettimeofday(&t0, NULL);
  i = 0;
  while ((c = getc(fp)) != EOF)
    i++;
  gettimeofday(&t1, NULL);
  report("5. getc   <- file", i, elapsed_ms(&t0, &t1));
  fclose(fp);

  /* ---- 6. printf, stdout redirected to a file: same work as block 4,
            plus write_sem at printf.c:62 and :71 ---- */
  if (!freopen(PATH2, "w", stdout))
    {
      fprintf(stderr, "STOP freopen of stdout onto %s failed\n", PATH2);
      remove(PATH);
      return 1;
    }
  gettimeofday(&t0, NULL);
  for (i = 0; i < NLINE; i++)
    printf("line %ld\n", i);
  fflush(stdout);
  gettimeofday(&t1, NULL);
  report("6. printf -> file (redir)", NLINE, elapsed_ms(&t0, &t1));

  remove(PATH);
  fprintf(stderr, "\nblock 4 vs block 6 is the write_sem cost; blocks 1-5 are the\n");
  fprintf(stderr, "locking cost against the unpatched build.\nDONE\n");
  return 0;
}
