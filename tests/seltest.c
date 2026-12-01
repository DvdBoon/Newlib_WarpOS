/*
 * seltest - finding 26: select() dereferenced a NULL timeout, and its
 *           no-descriptor path called usleep(0), whose EINVAL survived.
 *
 * Found by enumerating population E (every expression in libgloss that converts
 * a time quantity into smaller units: 7 files, 5 sites after subtraction).  The
 * width property it was built for found NOTHING -- all five sites are safe.
 * Reading them is what turned these up.
 *
 * select.c now:
 *   - :312  if (!timeout) waits in MAX_WAIT_MICROS chunks for ever, with
 *           SIGBREAKF_CTRL_C in the mask on every chunk, instead of reading
 *           through a NULL pointer.  POSIX: a NULL timeout blocks until a
 *           descriptor is ready, and with no descriptors that is indefinite.
 *   - guards the usleep() call with "if (timeout->tv_usec)", because usleep(0)
 *     returns -1 and sets EINVAL (usleep.c:27) and select.c dropped the -1 but
 *     left the errno, undoing its own errno = 0 at :216.
 *
 * NOTHING HERE WAITS WITHOUT A BOUND unless you ask for it.
 * Blocks 1-4 take about 3.75 seconds in total and always return.
 * Block 5 BLOCKS FOR EVER by design and runs ONLY after
 *
 *     setenv SELNULL 1
 *
 * and is then escaped with Ctrl-C.  That escape is read, not assumed:
 * select.c:316 passes SIGBREAKF_CTRL_C as WaitTime()'s signal mask, and
 * WaitTime is powerpc.library LVO -552 whose FIRST argument IS the mask
 * (myWaitTime, D:\powerpclib\lib\functionsppc.c:2542, waits on
 * "signals | SIGF_WAIT" at :2612).  A mask of 0 is what made an earlier
 * version of this wait unbreakable.
 *
 * Blocks 1 and 2 DISCRIMINATE: before the fix both left errno = EINVAL on a
 * successful 0 return, because both have tv_usec == 0.
 * Blocks 3 and 4 are CONTROLS: tv_usec != 0, so usleep() was always called
 * with a legal value and they behaved correctly before the fix too.  They are
 * here to show the normal timed path still works.
 *
 * Four blocks in the mask, 15.  Block 5 reports separately.
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include <sys/time.h>
#include <sys/types.h>
#include <unistd.h>

static int mask = 0;

static void pass(int bit, const char *what)
{
	mask |= (1 << bit);
	printf("    PASS  %s\n", what);
}

/* milliseconds since an arbitrary origin, from gettimeofday(); gettod.c:29
   derives tv_usec from ds_Tick, so the resolution is one 50 Hz tick = 20 ms. */
static unsigned long now_ms(void)
{
	struct timeval tv;
	gettimeofday(&tv, 0);
	return (unsigned long)tv.tv_sec * 1000UL
	     + (unsigned long)tv.tv_usec / 1000UL;
}

/* One bounded case: select() with no descriptors and the given timeout.
   Checks the return, the errno and the elapsed time. */
static int timed_case(int bit, const char *label, unsigned long secs,
                      unsigned long usecs, unsigned long lo_ms,
                      unsigned long hi_ms)
{
	struct timeval tv;
	unsigned long t0, t1, el;
	int rc, e;

	tv.tv_sec  = secs;
	tv.tv_usec = usecs;

	errno = 0;
	t0 = now_ms();
	rc = select(0, (fd_set *)0, (fd_set *)0, (fd_set *)0, &tv);
	t1 = now_ms();
	e  = errno;
	el = t1 - t0;

	printf("    select(0,NULL,NULL,NULL,{%lu,%lu}) = %d, errno=%d %s\n",
	       secs, usecs, rc, e, e ? strerror(e) : "clean");
	printf("    elapsed %lu ms (want %lu..%lu)\n", el, lo_ms, hi_ms);

	if (rc != 0) {
		printf("    FAIL  a timeout with no descriptors must return 0\n");
		return 0;
	}
	if (e != 0) {
		printf("    FAIL  errno was left set on a SUCCESSFUL return.\n");
		printf("          EINVAL here is the usleep(0) clobber: select.c\n");
		printf("          called usleep(timeout->tv_usec) with tv_usec 0,\n");
		printf("          usleep.c:27 rejected it, and the errno survived.\n");
		return 0;
	}
	if (el < lo_ms || el > hi_ms) {
		printf("    FAIL  outside the window, so the wait itself is wrong\n");
		return 0;
	}
	pass(bit, label);
	return 1;
}

int main(void)
{
	char *env;
	int nullmode, i;

	printf("seltest - select() with a NULL timeout, and the usleep(0) errno\n\n");

	env = getenv("SELNULL");
	nullmode = (env && !strcmp(env, "1"));

	/* ---------------------------------------------------------------- 1 */
	printf("1. the poll idiom: {0,0} must return at once, errno clean  <-- fix\n");
	timed_case(0, "{0,0} returned 0 immediately with errno untouched",
	           0, 0, 0, 400);

	/* ---------------------------------------------------------------- 2 */
	printf("2. whole seconds, tv_usec 0: {2,0}  <-- fix\n");
	timed_case(1, "{2,0} waited ~2 s and left errno clean",
	           2, 0, 1500, 2900);

	/* ---------------------------------------------------------------- 3 */
	printf("3. CONTROL, sub-second only: {0,500000}\n");
	timed_case(2, "{0,500000} waited ~0.5 s (normal path unbroken)",
	           0, 500000, 300, 1100);

	/* ---------------------------------------------------------------- 4 */
	printf("4. CONTROL, both parts: {1,250000}\n");
	timed_case(3, "{1,250000} waited ~1.25 s (normal path unbroken)",
	           1, 250000, 900, 2100);

	/* ---------------------------------------------------------------- 5 */
	printf("5. the NULL timeout itself\n");
	if (!nullmode) {
		printf("    SKIPPED, and this is the block that tests the crash.\n");
		printf("    select(0,NULL,NULL,NULL,NULL) must BLOCK FOR EVER: there\n");
		printf("    are no descriptors, so nothing can ever become ready, and\n");
		printf("    POSIX says a NULL timeout blocks until something is.\n");
		printf("    It is not run by default because it cannot return.\n");
		printf("    To run it:   setenv SELNULL 1   then start this again,\n");
		printf("    and press Ctrl-C to end the wait.  Before the fix this\n");
		printf("    read through the NULL pointer instead of blocking; what\n");
		printf("    address 0 holds on this machine was never measured.\n");
	}
	else {
		unsigned long t0, t1;
		int rc, e;

		printf("    SELNULL=1, so this WILL block.  Press Ctrl-C to end it.\n");
		printf("    Expect: -1 with errno EINTR, after however long you wait.\n");
		fflush(stdout);

		errno = 0;
		t0 = now_ms();
		rc = select(0, (fd_set *)0, (fd_set *)0, (fd_set *)0,
		            (struct timeval *)0);
		t1 = now_ms();
		e  = errno;

		printf("\n    select(0,NULL,NULL,NULL,NULL) = %d, errno=%d %s\n",
		       rc, e, e ? strerror(e) : "clean");
		printf("    it blocked for %lu ms\n", t1 - t0);

		if (rc == 0)
			printf("    FAIL  it returned 0 without blocking: a NULL timeout\n"
			       "          must not be treated as an expired one\n");
		else if (rc == -1 && e == EINTR)
			printf("    PASS  blocked until Ctrl-C, then -1/EINTR\n");
		else
			printf("    FAIL  returned %d with errno %d; wanted -1/EINTR\n",
			       rc, e);
	}

	printf("\nblocks passed: ");
	for (i = 0; i < 4; i++)
		printf("%d", (mask & (1 << i)) ? 1 : 0);
	printf("   mask = %d of 15   (SELNULL %s)\n", mask,
	       nullmode ? "= 1, block 5 ran" : "not set, block 5 skipped");
	printf("%s\n", mask == 15 ? "ALL FOUR PASSED"
	                          : "SOME BLOCKS FAILED - read above");
	return mask;
}
