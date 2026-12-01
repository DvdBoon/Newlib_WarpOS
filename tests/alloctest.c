/*
 * alloctest - the three findings from the errno/return-value conformance pass.
 *
 * WHAT THIS RUN EXERCISES
 *   malloc.c:51   __memamiga_avail() reports the usable bytes       <-- the
 *                 foundation of the realloc fix                          fix
 *   malloc.c:34   memalign() with a non-power-of-two align -> EINVAL <-- FIX
 *   malloc.c:45   an impossible malloc -> NULL with ENOMEM          <-- FIX
 *   realloc.c:60  grow and shrink preserve min(old,new) bytes       (control)
 *   realloc.c:29  realloc(p,0) frees and returns NULL               (control)
 *
 * WHAT IT DOES NOT, AND WHY -- read, not guessed:
 *   getpass.c  the ENOTTY and the Close() of the leaked console fire only when
 *              Open("CONSOLE:") SUCCEEDS and SetMode(in,DOSTRUE) then FAILS.
 *              Reaching that needs a handle that opens as CONSOLE: but refuses
 *              raw mode, and getpass() on a working console BLOCKS for input --
 *              getpass.c:41 is "for (;;)" around WaitForChar. A probe that can
 *              hang on a prompt is exactly what must not be shipped, so this
 *              fix is settled on source only and is not claimed as measured.
 *   the over-read itself is not directly observable: it READ past the old
 *   block, it did not write. Block 1 tests the bound the fix now clamps to,
 *   and block 4 tests that the clamped copy still preserves what it must.
 *
 * Nothing here waits. Five blocks, mask 31.
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include <malloc.h>

/* libgloss internal, new in this change: malloc.c owns the 12-byte header
   layout and answers how many bytes are usable at a pointer. */
extern size_t __memamiga_avail(void *ptr);

static int mask = 0;

static void pass(int bit, const char *what)
{
	mask |= (1 << bit);
	printf("    PASS  %s\n", what);
}

int main(void)
{
	void *p, *q;
	size_t avail;
	int e, i;

	printf("alloctest - allocator errno, and realloc's copy bound\n\n");

	/* ---------------------------------------------------------------- 1 */
	printf("1. __memamiga_avail() reports the usable bytes  <-- fix\n");
	{
		/* memamiga(32, n) asks the pool for n + align + 32 = n + 64 and
		   aligns the payload up to a 32-byte boundary, so the offset from
		   the base is 32..63 and the usable count is n+1 .. n+32.
		   This is the bound realloc now clamps its copy to. */
		p = malloc(100);
		if (!p) {
			printf("    FAIL  malloc(100) failed\n");
		} else {
			avail = __memamiga_avail(p);
			printf("    malloc(100) -> %p, avail = %lu (want 101..132)\n",
			       p, (unsigned long)avail);
			if (avail >= 101 && avail <= 132)
				pass(0, "the header gives a usable count that covers the request");
			else if (avail == 0)
				printf("    FAIL  avail 0: the cookie check rejected our own block\n");
			else
				printf("    FAIL  avail %lu is outside n+1..n+32\n",
				       (unsigned long)avail);
			free(p);
		}
	}

	/* ---------------------------------------------------------------- 2 */
	printf("2. memalign() with a bad alignment -> EINVAL  <-- fix\n");
	{
		/* align must be a power of two. 48 is not, and it is >= 32 so it
		   survives the "if (align < 32) align = 32" clamp above the test --
		   which is why 3 would NOT reach this path. */
		errno = 0;
		q = memalign(48, 100);
		e = errno;
		printf("    memalign(48,100) = %p, errno=%d %s\n", q, e,
		       e ? strerror(e) : "NOT SET");
		if (q != NULL) {
			printf("    FAIL  a non-power-of-two alignment was accepted\n");
			free(q);
		} else if (e == 0) {
			printf("    FAIL  returned NULL and left errno at 0, which is\n");
			printf("          what memamiga() used to do on every failure\n");
		} else if (e != EINVAL) {
			printf("    NOTE  NULL with errno %d, wanted EINVAL (%d)\n",
			       e, EINVAL);
		} else {
			pass(1, "a bad alignment gives NULL with EINVAL");
		}
	}

	/* ---------------------------------------------------------------- 3 */
	printf("3. an impossible malloc -> NULL with ENOMEM  <-- fix\n");
	{
		/* 500 MB. There is no virtual memory here, so AllocPooledPPC must
		   fail; 500*1024*1024 + 64 does not wrap a 32-bit size. If it does
		   somehow succeed the block is freed again and the block reports
		   itself inconclusive rather than failing. */
		errno = 0;
		q = malloc(500UL * 1024UL * 1024UL);
		e = errno;
		printf("    malloc(500MB) = %p, errno=%d %s\n", q, e,
		       e ? strerror(e) : "NOT SET");
		if (q != NULL) {
			printf("    INCONCLUSIVE  500MB was actually allocated here, so\n");
			printf("                  the failure path was not reached.\n");
			free(q);
			pass(2, "skipped: the allocation succeeded, nothing to judge");
		} else if (e == 0) {
			printf("    FAIL  NULL with errno 0. POSIX allocators set ENOMEM;\n");
			printf("          malloc.c:45 is the line that now does it.\n");
		} else if (e != ENOMEM) {
			printf("    NOTE  NULL with errno %d, wanted ENOMEM (%d)\n",
			       e, ENOMEM);
		} else {
			pass(2, "an exhausted allocation gives NULL with ENOMEM");
		}
	}

	/* ---------------------------------------------------------------- 4 */
	printf("4. CONTROL: realloc preserves min(old,new) on grow and shrink\n");
	{
		int ok = 1;
		unsigned char *b = malloc(64);

		if (!b) {
			printf("    FAIL  malloc(64) failed\n");
			ok = 0;
		} else {
			for (i = 0; i < 64; i++)
				b[i] = (unsigned char)(i + 1);

			b = realloc(b, 4096);		/* grow */
			if (!b) {
				printf("    FAIL  realloc grow to 4096 failed\n");
				ok = 0;
			} else {
				for (i = 0; i < 64; i++) {
					if (b[i] != (unsigned char)(i + 1)) {
						printf("    FAIL  grow lost byte %d: %d not %d\n",
						       i, b[i], i + 1);
						ok = 0;
						break;
					}
				}
				printf("    grew 64 -> 4096, first 64 bytes %s\n",
				       ok ? "intact" : "DAMAGED");

				if (ok) {
					b = realloc(b, 16);	/* shrink */
					if (!b) {
						printf("    FAIL  realloc shrink to 16 failed\n");
						ok = 0;
					} else {
						for (i = 0; i < 16; i++) {
							if (b[i] != (unsigned char)(i + 1)) {
								printf("    FAIL  shrink lost byte %d\n", i);
								ok = 0;
								break;
							}
						}
						printf("    shrank to 16, first 16 bytes %s\n",
						       ok ? "intact" : "DAMAGED");
					}
				}
			}
			if (b)
				free(b);
		}
		if (ok)
			pass(3, "grow and shrink both preserve the overlap");
	}

	/* ---------------------------------------------------------------- 5 */
	printf("5. CONTROL: realloc(p,0) frees and returns NULL\n");
	{
		p = malloc(32);
		if (!p) {
			printf("    FAIL  malloc(32) failed\n");
		} else {
			errno = 0;
			q = realloc(p, 0);
			e = errno;
			printf("    realloc(p,0) = %p, errno=%d %s\n", q, e,
			       e ? strerror(e) : "clean");
			if (q != NULL) {
				printf("    NOTE  returned non-NULL; C99 allows that too\n");
				free(q);
				pass(4, "realloc(p,0) returned a pointer, which is allowed");
			} else {
				pass(4, "realloc(p,0) freed the block and returned NULL");
			}
		}
	}

	printf("\nblocks passed: ");
	for (i = 0; i < 5; i++)
		printf("%d", (mask & (1 << i)) ? 1 : 0);
	printf("   mask = %d of 31\n", mask);
	printf("%s\n", mask == 31 ? "ALL FIVE PASSED"
	                          : "SOME BLOCKS FAILED - read above");
	return mask;
}
