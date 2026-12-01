/*
 * sleeptest - sleep() now returns the unslept remainder (finding 20).
 *
 * sys/unistd.h:229 declares "unsigned sleep (unsigned int __seconds)".
 * libgloss had "void sleep(int secs)", so a caller including <unistd.h> read r3
 * for a value that was never set.  Measured: compiling the old sleep.c with
 * <unistd.h> in scope gives "error: conflicting types for 'sleep'"; the new one
 * compiles clean.
 *
 * It also could not be interrupted: WaitTime()'s first argument is a signal mask
 * (powerpc.library LVO -552), and passing 0 left the deadline as the only
 * wakeup -- myWaitTime waits on "signals | SIGF_WAIT"
 * (powerpclib/lib/functionsppc.c:2612).
 *
 * Three blocks, mask 7.  Block 3 asks you to press Ctrl-C, and it is BOUNDED:
 * if you do nothing it ends by itself after 30 seconds.  Nothing here can hang.
 */

#include <stdio.h>
#include <string.h>
#include <errno.h>
#include <unistd.h>

static int mask = 0;

static void pass(int bit, const char *what)
{
	mask |= (1 << bit);
	printf("    PASS  %s\n", what);
}

int main(void)
{
	unsigned left;
	int i;

	printf("sleeptest - sleep()'s return value and its interruptibility\n\n");

	/* ---------------------------------------------------------------- 1 */
	printf("1. sleep(0) returns at once with 0\n");
	{
		errno = 0;
		left = sleep(0);
		printf("    sleep(0) = %u, errno=%d\n", left, errno);
		if (left == 0)
			pass(0, "sleep(0) returns 0");
		else
			printf("    FAIL  expected 0\n");
	}

	/* ---------------------------------------------------------------- 2 */
	printf("2. sleep(2) sleeps the whole interval and returns 0\n");
	printf("    (it should pause about two seconds here)\n");
	fflush(stdout);
	{
		errno = 0;
		left = sleep(2);
		printf("    sleep(2) = %u, errno=%d\n", left, errno);
		if (left == 0)
			pass(1, "a completed sleep returns 0");
		else
			printf("    FAIL  a full sleep reported %u seconds unslept\n", left);
	}

	/* ---------------------------------------------------------------- 3 */
	printf("3. sleep(30) interrupted by Ctrl-C returns the remainder\n");
	printf("    PRESS Ctrl-C NOW -- or wait, it ends by itself in 30 seconds.\n");
	printf("    Before the fix Ctrl-C did nothing at all here.\n");
	fflush(stdout);
	{
		errno = 0;
		left = sleep(30);
		printf("    sleep(30) = %u, errno=%d %s\n", left, errno,
		       errno ? strerror(errno) : "-");
		if (left > 0 && errno == EINTR)
			pass(2, "Ctrl-C cut it short and the remainder came back");
		else if (left == 0 && errno == 0)
			printf("    NOT INTERRUPTED -- the full 30 s elapsed, so this block\n"
			       "    says nothing about Ctrl-C. Run it again and press it.\n");
		else
			printf("    FAIL  returned %u with errno %d\n", left, errno);
	}

	printf("\nblocks passed: ");
	for (i = 0; i < 3; i++)
		printf("%d", (mask & (1 << i)) ? 1 : 0);
	printf("   mask = %d of 7\n", mask);
	if (mask == 7)
		printf("ALL PASSED\n");
	else if (mask == 3)
		printf("1 and 2 PASSED - block 3 needs a Ctrl-C to mean anything\n");
	else
		printf("SOME BLOCKS FAILED - read above\n");
	return mask;
}
