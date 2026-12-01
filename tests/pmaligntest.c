/* pmaligntest - posix_memalign, newly written for libgloss, and the
 * aligned_alloc() it unblocks.
 *
 * WHY THIS EXISTS.  The undefined-symbol sweep over the 34 installed archives
 * found that libcwos.a ships lib_a-aligned_alloc.o, whose only act is
 *     aligned_alloc.c:35   error = posix_memalign(&p, alignment, size);
 * and that nothing under /gg defined posix_memalign.  Measured, not inferred:
 * a caller FAILED to link with "undefined reference to posix_memalign" both at
 * -O0 with the result escaping and with -u aligned_alloc forcing the member in.
 * newlib ships no generic implementation (only machine/spu, sys/linux and an
 * RTEMS stub, none built for this target), so it was written in
 * libgloss/mallocglue.c beside memalign, and the same link now succeeds.
 *
 * WHAT IT RUNS AGAINST.  A patched libglosswos.a; /gg is untouched until this
 * passes.  posix_memalign calls memalign (mallocglue.c), which is
 * memamiga(align, nbytes) (malloc.c:20) over AllocPooledPPC.  So this exercises
 * the real pool allocator, not a stub.
 *
 * WHAT IT DECIDES.  Linking is not working.  memamiga computes its user pointer
 * as (a + align+31) & -align out of a block of nbytes+align+32, and writes a
 * 12-byte header below it (cookie, base, size) that free() reads back.  Whether
 * that arithmetic actually yields the requested alignment, and whether the
 * block is writable and freeable afterwards, is what no link test can say.
 *
 * THE DIVERGENCE THIS INTRODUCES ON PURPOSE.  memamiga:7-8 raises any alignment
 * below 32 to 32 BEFORE its power-of-two test at :9, so memalign(3, n) succeeds
 * there with 32-byte alignment.  POSIX requires EINVAL for 3, so the validation
 * lives in posix_memalign and the two functions now disagree.  Block 6 measures
 * exactly that disagreement, so it cannot be mistaken for a bug later.
 *
 * ERRNO.  posix_memalign reports by RETURN VALUE, so block 5 sets errno to a
 * sentinel no call here produces and requires it unchanged across an EINVAL
 * return.  Every errno test below names the value it expects: a block that only
 * tests "errno != 0" passes while printing the wrong number, which is how
 * guardtest hid a chmod defect in plain sight.
 *
 * stdlib.h:288-289 declares posix_memalign __nonnull((1)) __result_use_check,
 * so every call below consumes its return value, and none passes NULL.
 *
 * Exit code is the bitmask + 128, per the campaign procedure, so the Shell RC
 * carries it: all eight blocks = 255 + 128 = 383.
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include <malloc.h>

static int mask = 0;

static void pass(int bit, const char *what)
{
  mask |= (1 << (bit - 1));
  printf("    PASS  %s\n", what);
}

static void fail(int bit, const char *what)
{
  (void) bit;
  printf("    FAIL  %s\n", what);
}

/* The largest power of two that divides p, so a report says what alignment was
   really delivered and not merely whether the asked-for one was met.  32 is
   expected even for smaller requests (memamiga:7-8). */
static unsigned long real_align(void *p)
{
  unsigned long a = (unsigned long) p;
  unsigned long k = 1;

  if (a == 0)
    return 0;
  while ((a & k) == 0 && k < 0x10000UL)
    k <<= 1;
  return k;
}

/* Write a pattern over the whole block and read it back, so "usable" means
   used.  Returns 1 if every byte survived. */
static int usable(void *p, size_t n)
{
  unsigned char *b = (unsigned char *) p;
  size_t i;

  for (i = 0; i < n; i++)
    b[i] = (unsigned char) (i * 7u + 3u);
  for (i = 0; i < n; i++)
    if (b[i] != (unsigned char) (i * 7u + 3u))
      return 0;
  return 1;
}

int main(void)
{
  printf("pmaligntest - posix_memalign and aligned_alloc\n");
  printf("EINVAL=%d ENOMEM=%d sizeof(void*)=%d\n\n",
         EINVAL, ENOMEM, (int) sizeof(void *));

  /* ---------------------------------------------------------------- 1 ---- */
  printf("1. aligned_alloc(16, 64): the call that could not link at all\n");
  {
    void *p = aligned_alloc(16, 64);

    printf("      returned %08lx, really aligned to %lu bytes\n",
           (unsigned long) p, real_align(p));
    if (p == NULL)
      fail(1, "aligned_alloc returned NULL");
    else if ((unsigned long) p % 16 != 0)
      fail(1, "not aligned to the 16 bytes it was asked for");
    else if (!usable(p, 64))
      fail(1, "64 bytes written did not read back");
    else
      {
        free(p);
        printf("      written, verified and freed\n");
        pass(1, "aligned_alloc works end to end");
      }
  }

  /* ---------------------------------------------------------------- 2 ---- */
  printf("\n2. posix_memalign(&p, 8, 100): must return exactly 0\n");
  {
    void *p = (void *) 0xdeadbeefUL;
    int rc = posix_memalign(&p, 8, 100);

    printf("      rc=%d  p=%08lx  really aligned to %lu\n",
           rc, (unsigned long) p, real_align(p));
    if (rc != 0)
      fail(2, "a valid request did not return 0");
    else if (p == NULL || p == (void *) 0xdeadbeefUL)
      fail(2, "rc was 0 but *memptr was not written");
    else if ((unsigned long) p % 8 != 0)
      fail(2, "not aligned to 8");
    else if (!usable(p, 100))
      fail(2, "100 bytes written did not read back");
    else
      {
        free(p);
        pass(2, "8-byte request honoured, usable, freed");
      }
  }

  /* ---------------------------------------------------------------- 3 ---- */
  printf("\n3. a LARGE alignment, 1024 - where memamiga's (a+align+31) & -align\n");
  printf("   arithmetic has the most room to be wrong\n");
  {
    void *p = NULL;
    int rc = posix_memalign(&p, 1024, 10);

    printf("      rc=%d  p=%08lx  really aligned to %lu\n",
           rc, (unsigned long) p, real_align(p));
    if (rc != 0)
      fail(3, "1024-byte alignment was refused");
    else if ((unsigned long) p % 1024 != 0)
      fail(3, "p is not on a 1024-byte boundary");
    else if (!usable(p, 10))
      fail(3, "the 10 bytes asked for are not usable");
    else
      {
        free(p);
        pass(3, "1024-byte alignment delivered, usable, freed");
      }
  }

  /* ---------------------------------------------------------------- 4 ---- */
  printf("\n4. the two EINVAL cases, expecting %d exactly\n", EINVAL);
  {
    void *q3 = (void *) 0x11111111UL;
    void *q2 = (void *) 0x22222222UL;
    int rc3, rc2, ok = 1;

    rc3 = posix_memalign(&q3, 3, 10);	/* not a power of two */
    rc2 = posix_memalign(&q2, 2, 10);	/* power of two, but < sizeof(void*) */
    printf("      alignment 3: rc=%d  (q=%08lx, must be untouched 11111111)\n",
           rc3, (unsigned long) q3);
    printf("      alignment 2: rc=%d  (q=%08lx, must be untouched 22222222)\n",
           rc2, (unsigned long) q2);

    if (rc3 != EINVAL)
      { printf("      alignment 3 gave %d, wanted %d\n", rc3, EINVAL); ok = 0; }
    if (rc2 != EINVAL)
      { printf("      alignment 2 gave %d, wanted %d\n", rc2, EINVAL); ok = 0; }
    if (q3 != (void *) 0x11111111UL || q2 != (void *) 0x22222222UL)
      { printf("      *memptr was written on a failing call\n"); ok = 0; }

    if (ok) pass(4, "both invalid alignments return EINVAL and write nothing");
    else    fail(4, "an invalid alignment was mishandled");
  }

  /* ---------------------------------------------------------------- 5 ---- */
  printf("\n5. errno must survive an EINVAL return untouched\n");
  printf("   (the error is the return value; 1234 is a sentinel no call sets)\n");
  {
    void *q = NULL;
    int rc, saved;

    errno = 1234;
    rc = posix_memalign(&q, 3, 10);
    saved = errno;
    printf("      rc=%d  errno=%d  (wanted rc=%d, errno=1234)\n",
           rc, saved, EINVAL);

    if (rc == EINVAL && saved == 1234)
      pass(5, "EINVAL returned and errno left alone");
    else
      fail(5, "either the return value or errno is wrong");
  }

  /* ---------------------------------------------------------------- 6 ---- */
  printf("\n6. THE DELIBERATE DIVERGENCE: memalign(3,64) succeeds here,\n");
  printf("   posix_memalign(&p,3,64) must not.  memamiga:7-8 raises 3 to 32\n");
  printf("   before its own power-of-two test, POSIX wants EINVAL.\n");
  {
    void *m = memalign(3, 64);
    void *p = (void *) 0x33333333UL;
    int rc = posix_memalign(&p, 3, 64);
    int ok = 1;

    printf("      memalign(3,64)       = %08lx  (aligned to %lu)\n",
           (unsigned long) m, real_align(m));
    printf("      posix_memalign(..3..) rc=%d  (wanted %d)\n", rc, EINVAL);

    if (m == NULL)
      { printf("      memalign(3,..) returned NULL - memamiga:7-8 is not\n");
        printf("      doing what malloc.c says, which changes the story\n");
        ok = 0; }
    else if (!usable(m, 64))
      { printf("      memalign's block is not usable\n"); ok = 0; }
    if (rc != EINVAL)
      { printf("      posix_memalign accepted alignment 3\n"); ok = 0; }
    if (p != (void *) 0x33333333UL)
      { printf("      and it wrote *memptr while failing\n"); ok = 0; }

    if (m != NULL)
      free(m);
    if (ok) pass(6, "the two functions disagree exactly as intended");
    else    fail(6, "the divergence is not what the source claims");
  }

  /* ---------------------------------------------------------------- 7 ---- */
  printf("\n7. aligned_alloc with a bad alignment must give NULL\n");
  printf("   (aligned_alloc.c:37 returns NULL when posix_memalign != 0)\n");
  {
    void *p = aligned_alloc(3, 64);

    printf("      aligned_alloc(3,64) = %08lx  (wanted 0)\n", (unsigned long) p);
    if (p == NULL)
      pass(7, "a bad alignment propagates as NULL");
    else
      {
        free(p);
        fail(7, "aligned_alloc returned memory for alignment 3");
      }
  }

  /* ---------------------------------------------------------------- 8 ---- */
  printf("\n8. size 0 - POSIX permits either a unique pointer or an error,\n");
  printf("   so this block reports which and fails only on a third answer\n");
  {
    void *p = (void *) 0x44444444UL;
    int rc = posix_memalign(&p, 16, 0);

    printf("      rc=%d  p=%08lx\n", rc, (unsigned long) p);
    if (rc == 0 && p != NULL && p != (void *) 0x44444444UL)
      {
        printf("      a unique pointer, which memamiga gives since it asks\n");
        printf("      AllocPooledPPC for nbytes+align+32 = 48 bytes\n");
        free(p);
        pass(8, "size 0 returns a freeable unique pointer");
      }
    else if (rc == ENOMEM || rc == EINVAL)
      {
        printf("      refused with %d, also conformant\n", rc);
        pass(8, "size 0 refused, which POSIX allows");
      }
    else
      fail(8, "size 0 gave neither a pointer nor a documented error");
  }

  {
    int i;
    printf("\nblocks passed: ");
    for (i = 1; i <= 8; i++) putchar((mask & (1 << (i - 1))) ? '1' : '0');
    printf("   mask = %d of 255\n", mask);
    printf(mask == 255 ? "ALL PASSED\n" : "SOMETHING FAILED\n");
    printf("exit code will be %d (mask + 128)\n", mask + 128);
  }
  return mask + 128;
}
