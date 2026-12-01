/*
 * nstest - nanosleep()'s remaining_time and its range (findings 21, 22).
 *
 * nanosleep.c:26 declared "struct timeval reqtv;" and nothing assigned it;
 * :50-51 then read reqtv.tv_sec and reqtv.tv_usec to work out how much of the
 * request was left. reqtv appears exactly three times in the whole repo -- that
 * declaration and those two reads -- so the remainder came from whatever was on
 * the stack, on every call with a non-NULL remaining_time.
 *
 * And "mydelay = requested_time->tv_sec * USEC_PER_SEC" was an int, so a
 * request above about 2147 seconds overflowed. The wait is now split into
 * whole-second chunks of at most 1000 s, each fitting a ULONG as microseconds.
 *
 * Blocks 4 and 5 need a Ctrl-C. Block 4 is bounded at 20 s. BLOCK 5 IS NOT --
 * it asks for 2500 seconds deliberately, because that is the case the old int
 * could not express. Press Ctrl-C; do not wait it out.
 *
 * Five blocks, mask 31.
 */

#include <stdio.h>
#include <string.h>
#include <errno.h>
#include <time.h>

/* time.h:210 declares nanosleep, but inside "#if defined(_POSIX_TIMERS)"
   (:176-215), which a default compile does not define -- so <time.h> alone
   leaves it implicitly declared. Declared here exactly as that line has it, so
   this probe tests the real signature rather than an implicit int(). */
extern int nanosleep (const struct timespec *rqtp, struct timespec *rmtp);

static int mask = 0;

static void pass(int bit, const char *what)
{
	mask |= (1 << bit);
	printf("    PASS  %s\n", what);
}

int main(void)
{
	struct timespec req, rem;
	int rc, i;

	printf("nstest - nanosleep()'s remaining_time and range\n\n");

	/* ---------------------------------------------------------------- 1 */
	printf("1. a completed nanosleep leaves no remainder\n");
	{
		req.tv_sec = 1;
		req.tv_nsec = 0;
		rem.tv_sec = 0x5A5A5A5A;        /* poison, so a missed write shows */
		rem.tv_nsec = 0x5A5A5A5A;
		errno = 0;
		rc = nanosleep(&req, &rem);
		printf("    nanosleep(1s) = %d, errno=%d, rem = %ld s %ld ns\n",
		       rc, errno, (long)rem.tv_sec, (long)rem.tv_nsec);
		if (rc != 0)
			printf("    FAIL  a full 1 s sleep reported %d\n", rc);
		else if (rem.tv_sec != 0 || rem.tv_nsec != 0)
			printf("    FAIL  remainder not zeroed on a completed sleep\n");
		else
			pass(0, "completed sleep, remainder 0");
	}

	/* ---------------------------------------------------------------- 2 */
	printf("2. tv_nsec exactly 1000000000 must be rejected\n");
	{
		req.tv_sec = 0;
		req.tv_nsec = 1000000000;
		errno = 0;
		rc = nanosleep(&req, NULL);
		printf("    nanosleep(0s,1e9ns) = %d, errno=%d (want -1, %d EINVAL)\n",
		       rc, errno, EINVAL);
		if (rc == -1 && errno == EINVAL)
			pass(1, "1e9 ns rejected");
		else
			printf("    FAIL  the old bound was \"> NSEC_PER_SEC\"\n");
	}

	/* ---------------------------------------------------------------- 3 */
	printf("3. a negative tv_nsec must be rejected\n");
	{
		req.tv_sec = 0;
		req.tv_nsec = -1;
		errno = 0;
		rc = nanosleep(&req, NULL);
		printf("    nanosleep(0s,-1ns)  = %d, errno=%d (want -1, %d EINVAL)\n",
		       rc, errno, EINVAL);
		if (rc == -1 && errno == EINVAL)
			pass(2, "negative tv_nsec rejected");
		else
			printf("    FAIL  nothing rejected a negative nanosecond count\n");
	}

	/* ---------------------------------------------------------------- 4 */
	printf("4. interrupted nanosleep: the remainder must be SANE\n");
	printf("    PRESS Ctrl-C NOW -- or wait, it ends by itself in 20 seconds.\n");
	fflush(stdout);
	{
		req.tv_sec = 20;
		req.tv_nsec = 0;
		rem.tv_sec = 0x5A5A5A5A;
		rem.tv_nsec = 0x5A5A5A5A;
		errno = 0;
		rc = nanosleep(&req, &rem);
		printf("    nanosleep(20s) = %d, errno=%d %s\n", rc, errno,
		       errno ? strerror(errno) : "-");
		printf("    rem = %ld s %ld ns\n", (long)rem.tv_sec, (long)rem.tv_nsec);
		if (rc == 0 && errno == 0) {
			printf("    NOT INTERRUPTED -- the full 20 s elapsed, so this block\n");
			printf("    says nothing about the remainder.\n");
		} else if (rc != -1 || errno != EINTR) {
			printf("    FAIL  expected -1 with EINTR\n");
		} else if (rem.tv_sec < 0 || rem.tv_nsec < 0) {
			printf("    FAIL  negative remainder -- the borrow is still wrong\n");
		} else if (rem.tv_nsec >= 1000000000) {
			printf("    FAIL  tv_nsec out of range\n");
		} else if (rem.tv_sec > 20) {
			printf("    FAIL  remainder larger than the request\n");
		} else {
			printf("    (roughly 20 minus the seconds you waited)\n");
			pass(3, "remainder is in range and plausible");
		}
	}

	/* ---------------------------------------------------------------- 5 */
	printf("5. 2500 seconds -- past the old int limit  <-- the mydelay fix\n");
	printf("    mydelay was an int, so tv_sec * 1000000 overflowed above ~2147.\n");
	printf("    PRESS Ctrl-C NOW. Do NOT wait this one out: it is 2500 seconds.\n");
	fflush(stdout);
	{
		req.tv_sec = 2500;
		req.tv_nsec = 0;
		rem.tv_sec = 0x5A5A5A5A;
		rem.tv_nsec = 0x5A5A5A5A;
		errno = 0;
		rc = nanosleep(&req, &rem);
		printf("    nanosleep(2500s) = %d, errno=%d\n", rc, errno);
		printf("    rem = %ld s %ld ns\n", (long)rem.tv_sec, (long)rem.tv_nsec);
		if (rc != -1 || errno != EINTR)
			printf("    FAIL  expected -1 with EINTR\n");
		else if (rem.tv_sec < 0 || rem.tv_nsec < 0 || rem.tv_nsec >= 1000000000)
			printf("    FAIL  remainder out of range\n");
		else if (rem.tv_sec > 2500)
			printf("    FAIL  remainder larger than the request\n");
		else if (rem.tv_sec < 2400)
			printf("    FAIL  only %ld s left of 2500 -- it waited far too long\n",
			       (long)rem.tv_sec);
		else
			pass(4, "a 2500 s request is expressed and interruptible");
	}

	printf("\nblocks passed: ");
	for (i = 0; i < 5; i++)
		printf("%d", (mask & (1 << i)) ? 1 : 0);
	printf("   mask = %d of 31\n", mask);
	if (mask == 31)
		printf("ALL PASSED\n");
	else if (mask == 15)
		printf("1-4 PASSED - block 5 needs a Ctrl-C to mean anything\n");
	else
		printf("SOME BLOCKS FAILED - read above\n");
	return mask;
}
