/*
 * chowntest - the one of three read-only-verified libgloss fixes whose
 * condition can actually be forced.
 *
 * chown.c:39 calls SetOwner(). On success :40-42 unlocks and returns 0. When
 * Examine() fails, :48-51 sets errno AND unlocks. But when SetOwner() failed,
 * the old code only called __seterrno() and fell through to "return -1" with no
 * UnLock -- finding 10. chown.c:46 now unlocks there too.
 *
 * A leaked lock does not change a return value, which is why this was only ever
 * verified by reading (warpos-libgloss-audit.md:386-389). It IS detectable, but
 * only if two things hold on this machine, and this probe measures both rather
 * than assuming them:
 *   1. an ACCESS_READ lock blocks a later EXCLUSIVE_LOCK
 *   2. SetOwner() actually fails here -- many AmigaOS filesystems do not
 *      implement the DOS_SET_OWNER packet at all
 * If either is false the leak is undetectable from userspace and the probe says
 * so instead of reporting a pass or a failure.
 *
 * Three blocks, mask 7. A fourth, optional observation for select()'s WaitTime
 * clamp comes AFTER the mask is printed, because it cannot finish quickly --
 * see the note there.
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include <unistd.h>
#include <sys/types.h>
#include <sys/stat.h>
#include <sys/time.h>

#pragma pack(push,2)
#include <dos/dos.h>
#include <proto/dos.h>
#pragma pack(pop)

#define F_OWN   "PROGDIR:ct_own"

static int mask = 0;

static void pass(int bit, const char *what)
{
	mask |= (1 << bit);
	printf("    PASS  %s\n", what);
}

static int make_file(const char *name, const char *text)
{
	FILE *f = fopen(name, "wb");
	if (!f)
		return 0;
	fputs(text, f);
	fclose(f);
	return 1;
}

int main(void)
{
	BPTR lr, lx;
	int chown_failed = 0;
	int read_blocks_excl = 0;
	int rc, i;

	printf("chowntest - chown()'s lock leak on a failed SetOwner (finding 10)\n\n");
	remove(F_OWN);

	if (!make_file(F_OWN, "owner test")) {
		printf("    could not create %s, stopping\n", F_OWN);
		return 0;
	}

	/* ---------------------------------------------------------------- 1 */
	printf("1. does an ACCESS_READ lock block a later EXCLUSIVE_LOCK here?\n");
	{
		lr = Lock((char *)F_OWN, ACCESS_READ);
		printf("    Lock(ACCESS_READ)    = %s\n", lr ? "got it" : "FAILED");
		if (!lr) {
			printf("    cannot take a read lock at all; the rest is untestable\n");
		} else {
			lx = Lock((char *)F_OWN, EXCLUSIVE_LOCK);
			printf("    Lock(EXCLUSIVE_LOCK) while holding it = %s\n",
			       lx ? "ALSO got it" : "refused");
			if (lx) {
				UnLock(lx);
				printf("    so a read lock does NOT block an exclusive one on this\n");
				printf("    filesystem -- a leaked read lock is INVISIBLE to this\n");
				printf("    test. Block 3 cannot prove anything and says so.\n");
			} else {
				read_blocks_excl = 1;
				pass(0, "a read lock blocks an exclusive one, so a leak is detectable");
			}
			UnLock(lr);
		}
	}

	/* ---------------------------------------------------------------- 2 */
	printf("2. does SetOwner() fail here, so the leak path runs at all?\n");
	{
		errno = 0;
		rc = chown(F_OWN, 0, 0);
		printf("    chown(ct_own,0,0)    = %d, errno=%d %s\n", rc, errno,
		       errno ? strerror(errno) : "-");
		if (rc == -1) {
			chown_failed = 1;
			pass(1, "chown failed, so chown.c's SetOwner branch was taken");
		} else {
			printf("    chown SUCCEEDED, so this filesystem implements SetOwner and\n");
			printf("    the failure branch did not run. The leak path is not\n");
			printf("    reachable on this volume; block 3 cannot prove anything.\n");
		}
	}

	/* ---------------------------------------------------------------- 3 */
	printf("3. after the failed chown, can we still take an EXCLUSIVE_LOCK?\n");
	if (!read_blocks_excl || !chown_failed) {
		printf("    SKIPPED -- block %s did not establish its precondition.\n",
		       !read_blocks_excl ? "1" : "2");
		printf("    The fix at chown.c:46 is therefore still verified by reading\n");
		printf("    only, exactly as before. Not a failure.\n");
	} else {
		lx = Lock((char *)F_OWN, EXCLUSIVE_LOCK);
		printf("    Lock(EXCLUSIVE_LOCK) = %s\n", lx ? "got it" : "REFUSED");
		if (lx) {
			UnLock(lx);
			pass(2, "no lock was leaked by the failed chown");
		} else {
			printf("    FAIL  the failed chown left its ACCESS_READ lock held --\n");
			printf("          chown.c:46's UnLock did not run\n");
		}
	}

	remove(F_OWN);

	printf("\nblocks passed: ");
	for (i = 0; i < 3; i++)
		printf("%d", (mask & (1 << i)) ? 1 : 0);
	printf("   mask = %d of 7\n", mask);
	if (mask == 7)
		printf("ALL PASSED - the chown lock leak is now MEASURED, not read\n");
	else if (!read_blocks_excl || !chown_failed)
		printf("PRECONDITION NOT MET - the leak is undetectable on this volume\n");
	else
		printf("SOME BLOCKS FAILED - read above\n");

	/* ------------------------------------------------- optional observation */
	printf("\n");
	printf("-------------------------------------------------------------\n");
	printf("OPTIONAL, and it will NOT finish: select()'s WaitTime clamp.\n");
	printf("select.c:286 is WaitTime(0, (tv_sec > 1000) ? 1000000000 :\n");
	printf("tv_sec * 1000000). tv_sec is an unsigned 32-bit field, so the old\n");
	printf("unclamped form wrapped: 4295 * 1000000 is 4295000000, minus 2^32 is\n");
	printf("32704 microseconds -- about 33 ms instead of 71 minutes.\n");
	printf("There is no fast PASS here, only a fast FAIL:\n");
	printf("  - returns almost at once  -> the wrap is STILL PRESENT\n");
	printf("  - just sits there         -> the clamp works (it waits 1000 s)\n");
	printf("Press Ctrl-C after a few seconds; that IS the pass.\n");
	printf("Calling select(0,NULL,NULL,NULL,{tv_sec=4295}) now...\n");
	fflush(stdout);
	{
		struct timeval tv;

		tv.tv_sec = 4295;
		tv.tv_usec = 0;
		rc = select(0, NULL, NULL, NULL, &tv);
		printf("select returned %d, errno=%d -- IF THAT WAS IMMEDIATE, THE WRAP\n",
		       rc, errno);
		printf("IS STILL THERE. If you waited ~16 minutes, the clamp is correct.\n");
	}
	return mask;
}
