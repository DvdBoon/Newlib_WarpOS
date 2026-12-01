/*
 * uttest - utime()/utimes() stamped an unconverted path (finding 23).
 *
 * Found by enumerating a population, not by noticing: of the libgloss files
 * that take a path, 19 call __amigapath(); subtracting left creat.c (delegates
 * to open), execl/execle/execlp/execvp (delegate to execve, which converts),
 * dirname.c (no filesystem call at all), pathconf.c (NULL-checks the path and
 * returns constants) -- and utime.c, which called
 * SetFileDate((STRPTR)file, &d) on the caller's raw POSIX path.
 * The old utime.o imported only DOSBase, PowerPCBase and __errno; the new one
 * imports __amigapath and __seterrno.
 *
 * Two other things in the same function: errno was set to ENOENT on every
 * failure whatever DOS said, and the microsecond carry tested
 * "tv_usec > 1000000" where a whole second is >=.
 *
 * RUN IT TWICE, as with glosstest: once normally, and once after
 * "setenv NOIXPATHS 1". __stdiowin.c:29 defaults __pathconv to 0 and :137-140
 * sets it only when NOIXPATHS is exactly "1"; with it clear, __amigapath()
 * returns the caller's own pointer and the conversion is a no-op, so block 5
 * can only mean something in the second run.
 *
 * Five blocks, mask 31. Nothing here waits.
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include <time.h>
#include <utime.h>
#include <sys/time.h>
#include <sys/stat.h>

/* <utime.h> includes <sys/utime.h>, and the INSTALLED copy of that
   (/gg/ppc-warpos/newlib/include/sys/utime.h:18) declares utime -- but the
   source tree's copy, which this build puts first via
   -I.../newlib/libc/include, does NOT: diff shows the installed file has two
   extra lines, the declaration and a blank one. So a build using the source
   include path gets an implicit declaration. Declared here exactly as the
   installed header has it. */
extern int utime(const char *file, const struct utimbuf *timep);

#define F_UT    "PROGDIR:ut_f"
#define F_SLASH "PROGDIR:ut_f"        /* block 5 rebuilds this with a // in it */
#define F_GONE  "PROGDIR:ut_no_such_file"

static int mask = 0;
static int pathconv_on = 0;

static void pass(int bit, const char *what)
{
	mask |= (1 << bit);
	printf("    PASS  %s\n", what);
}

static int make_file(const char *name)
{
	FILE *f = fopen(name, "wb");
	if (!f)
		return 0;
	fputs("utime test", f);
	fclose(f);
	return 1;
}

int main(void)
{
	struct stat st;
	struct utimbuf ub;
	struct timeval tv[2];
	char *env;
	time_t want;
	int rc, i;

	printf("uttest - utime()/utimes() path conversion and errno\n\n");
	remove(F_UT);

	/* ---------------------------------------------------------------- 1 */
	printf("1. which path mode is this run in?\n");
	{
		env = getenv("NOIXPATHS");
		pathconv_on = (env && !strcmp(env, "1"));
		printf("    NOIXPATHS = %s -> __amigapath() %s\n",
		       env ? env : "(unset)",
		       pathconv_on ? "converts into its static buffer"
		                   : "returns the caller's pointer unchanged");
		if (!make_file(F_UT))
			printf("    FAIL  could not create %s\n", F_UT);
		else
			pass(0, "test file created, mode reported");
	}

	/* ---------------------------------------------------------------- 2 */
	printf("2. utime() sets the time it was given\n");
	{
		want = 1000000000;              /* 2001-09-09, well inside range */
		ub.actime = want;
		ub.modtime = want;
		errno = 0;
		rc = utime(F_UT, &ub);
		printf("    utime(ut_f, %ld) = %d, errno=%d\n", (long)want, rc, errno);
		if (rc != 0)
			printf("    FAIL  utime refused an existing file\n");
		else if (stat(F_UT, &st) != 0)
			printf("    FAIL  stat failed\n");
		else {
			printf("    stat st_mtime = %ld (asked %ld, diff %ld)\n",
			       (long)st.st_mtime, (long)want,
			       (long)(st.st_mtime - want));
			if (st.st_mtime == want)
				pass(1, "the stamp round-trips exactly");
			else
				printf("    FAIL  stamp differs by %ld s\n",
				       (long)(st.st_mtime - want));
		}
	}

	/* ---------------------------------------------------------------- 3 */
	printf("3. the microsecond carry: tv_usec exactly 1000000\n");
	{
		/* tv_usec of a whole second must carry into tv_sec. The old test was
		   "> 1000000", so 1000000 stayed put and became 50 extra ticks --
		   d.ds_Tick = (t%%60)*50 + 50, which at t%%60 == 59 is 3000, past the
		   2999 a DateStamp tick field holds. */
		want = 1000000059;              /* chosen so t % 60 == 59 */
		tv[0].tv_sec = want;
		tv[0].tv_usec = 0;
		tv[1].tv_sec = want;
		tv[1].tv_usec = 1000000;
		errno = 0;
		rc = utimes(F_UT, tv);
		printf("    utimes(ut_f, %ld s + 1000000 us) = %d, errno=%d\n",
		       (long)want, rc, errno);
		if (rc != 0)
			printf("    FAIL  utimes refused it\n");
		else if (stat(F_UT, &st) != 0)
			printf("    FAIL  stat failed\n");
		else {
			printf("    stat st_mtime = %ld (want %ld, the carried second)\n",
			       (long)st.st_mtime, (long)(want + 1));
			if (st.st_mtime == want + 1)
				pass(2, "a whole second of microseconds carried");
			else
				printf("    FAIL  got %ld, so the carry did not happen\n",
				       (long)st.st_mtime);
		}
	}

	/* ---------------------------------------------------------------- 4 */
	printf("4. utime() on a missing file reports a real errno\n");
	{
		remove(F_GONE);
		errno = 0;
		ub.actime = ub.modtime = want;
		rc = utime(F_GONE, &ub);
		printf("    utime(missing) = %d, errno=%d %s\n", rc, errno,
		       errno ? strerror(errno) : "NOT SET");
		if (rc != -1)
			printf("    FAIL  it claimed to stamp a missing file\n");
		else if (errno == 0)
			printf("    FAIL  returned -1 and left errno at 0\n");
		else
			pass(3, "failure reports an errno from DOS");
	}

	/* ---------------------------------------------------------------- 5 */
	printf("5. a path needing conversion  <-- the fix\n");
	{
		/* My first attempt here used "PROGDIR://ut_f" and was WRONG: the
		   device-name conversion in __amigapath() is gated on
		   "if (*s1=='/')", so it only fires for paths that BEGIN with '/'
		   (/dh2/file -> dh2:file). "PROGDIR://ut_f" was merely slash-collapsed
		   to "PROGDIR:/ut_f" and handed back, which AmigaOS does not resolve
		   to the same file -- both modes failed and neither tested anything.

		   The '.'-removal loop does apply to any path and starts with c=1, so
		   "./ut_rel" becomes "ut_rel". With __pathconv clear, the raw
		   "./ut_rel" goes to SetFileDate() unchanged. */
		const char *rel = "ut_rel";
		const char *dotrel = "./ut_rel";

		remove(rel);
		if (!make_file(rel)) {
			printf("    FAIL  could not create %s in the current directory\n", rel);
		} else {
			want = 1100000000;
			ub.actime = ub.modtime = want;
			errno = 0;
			rc = utime(dotrel, &ub);
			printf("    utime(\"%s\", %ld) = %d, errno=%d %s\n",
			       dotrel, (long)want, rc, errno,
			       errno ? strerror(errno) : "-");

			if (!pathconv_on) {
				printf("    NOIXPATHS is not 1, so __amigapath() returned the\n");
				printf("    pointer unchanged and SetFileDate() saw \"./ut_rel\"\n");
				printf("    raw. Whatever happened above, it says nothing about\n");
				printf("    the conversion. Re-run after \"setenv NOIXPATHS 1\".\n");
				pass(4, "skipped: conversion inactive in this mode");
			} else if (rc != 0) {
				printf("    FAIL  conversion is on but \"./ut_rel\" was refused\n");
			} else if (stat(rel, &st) != 0) {
				printf("    FAIL  stat failed on %s\n", rel);
			} else {
				printf("    stat st_mtime = %ld (want %ld)\n",
				       (long)st.st_mtime, (long)want);
				if (st.st_mtime == want)
					pass(4, "\"./ut_rel\" was converted to \"ut_rel\" and stamped");
				else
					printf("    FAIL  the file was not stamped through that path\n");
			}
			remove(rel);
		}
	}

	remove(F_UT);

	printf("\nblocks passed: ");
	for (i = 0; i < 5; i++)
		printf("%d", (mask & (1 << i)) ? 1 : 0);
	printf("   mask = %d of 31   (NOIXPATHS %s)\n", mask,
	       pathconv_on ? "= 1" : "not set");
	printf("%s\n", mask == 31 ? "ALL PASSED" : "SOME BLOCKS FAILED - read above");
	return mask;
}
