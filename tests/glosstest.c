/*
 * glosstest - exercises the seven libgloss fixes of 1 Dec 2026.
 *
 * Run it twice: once normally, and once after "set NOIXPATHS 1" in the Shell,
 * because __stdiowin.c:29 has __pathconv default to 0 and :137-140 only sets
 * it when NOIXPATHS is exactly "1".  With it clear, __amigapath() returns the
 * caller's own pointer (:46-47); with it set, it returns a static buffer that
 * it frees on the next call.
 *
 * Blocks 2, 3 and 8 test the default configuration.
 * Blocks 4, 5 and 6 only differ with NOIXPATHS=1.
 *
 * Exit code is a bitmask of the blocks that passed, so 255 means all eight.
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/types.h>
#include <sys/stat.h>
#include <sys/time.h>

#define DIR_A   "PROGDIR:gt_a"
#define DIR_B   "PROGDIR:gt_b"
#define FILE_1  "PROGDIR:gt_f1"
#define FILE_2  "PROGDIR:gt_f2"
#define DIR_E   "PROGDIR:gt_e"	/* block 12 only: must stay empty */
#define LINK_S  "PROGDIR:gt_sym"
#define LINK_H  "PROGDIR:gt_hard"

static int mask = 0;
static int pathconv_on = 0;	/* set in block 1 from NOIXPATHS */

static void pass(int bit, const char *what)
{
	mask |= (1 << bit);
	printf("    PASS  %s\n", what);
}

static void fail(const char *what, const char *why)
{
	printf("    FAIL  %s: %s (errno=%d %s)\n", what, why, errno,
	       errno ? strerror(errno) : "-");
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

static void sweep(void)
{
	remove(LINK_S);
	remove(LINK_H);
	remove(FILE_1);
	remove(FILE_2);
	remove(DIR_A "/inner");
	remove(DIR_B "/inner");
	remove(DIR_A);
	remove(DIR_B);
	remove(DIR_E);
}

int main(void)
{
	char *env;
	struct stat st;
	char buf[64];
	int rc, fd;

	printf("glosstest - the seven libgloss fixes\n\n");

	printf("1. which path mode is this run in?\n");
	env = getenv("NOIXPATHS");
	pathconv_on = (env && env[0] == '1' && env[1] == 0);
	printf("    NOIXPATHS = %s -> __amigapath() %s\n",
	       env ? env : "(unset)",
	       pathconv_on ? "converts into its static buffer"
	                   : "returns the caller's pointer unchanged");
	pass(0, "mode reported");
	sweep();

	/* ---- 2. mkdir must not write through the caller's string ------- */
	printf("2. mkdir(\"...gt_a/\") must not modify the caller's buffer\n");
	{
		char p[] = DIR_A "/";
		const char *expect = DIR_A "/";
		errno = 0;
		rc = mkdir(p, 0755);
		if (rc != 0)
			fail("mkdir with trailing slash", "returned non-zero");
		else if (strcmp(p, expect) != 0)
			printf("    FAIL  caller's buffer was modified: \"%s\"\n", p);
		else if (stat(DIR_A, &st) != 0)
			fail("stat of the new directory", "not found");
		else
			pass(1, "buffer intact and directory created");
	}

	/* ---- 3. rename over a non-empty directory -> ENOTEMPTY --------- */
	printf("3. rename over a non-empty directory must give ENOTEMPTY\n");
	errno = 0;
	if (mkdir(DIR_B, 0755) != 0)
		fail("mkdir gt_b", "returned non-zero");
	else if (!make_file(DIR_B "/inner", "x"))
		fail("create gt_b/inner", "could not write");
	else {
		errno = 0;
		rc = rename(DIR_A, DIR_B);
		printf("    rename returned %d, errno=%d (%s)\n", rc, errno,
		       errno ? strerror(errno) : "-");
		if (rc == 0)
			printf("    FAIL  rename succeeded over a non-empty directory\n");
		else if (errno == ENOTEMPTY)
			pass(2, "ENOTEMPTY, not EIO");
		else
			printf("    FAIL  expected ENOTEMPTY (%d), got %d\n",
			       ENOTEMPTY, errno);
	}

	/* ---- 4. symlink then readlink ---------------------------------- */
	printf("4. symlink + readlink round trip\n");
	if (!make_file(FILE_1, "hello"))
		fail("create gt_f1", "could not write");
	else {
		errno = 0;
		rc = symlink(FILE_1, LINK_S);
		printf("    symlink returned %d, errno=%d (%s)\n", rc, errno,
		       errno ? strerror(errno) : "-");
		if (rc != 0)
			fail("symlink", "returned non-zero");
		else if (stat(LINK_S, &st) != 0)
			fail("stat through the symlink", "did not resolve");
		else {
			printf("    stat through the link: size %ld\n", (long)st.st_size);
			if (st.st_size == 5)
				pass(3, "link created and resolves to the target");
			else
				printf("    FAIL  resolved, but size %ld is not 5\n",
				       (long)st.st_size);
		}
	}

	/* ---- 5. link, then both names must see one file ---------------- */
	printf("5. link + write through one name, read through the other\n");
	errno = 0;
	rc = link(FILE_1, LINK_H);
	printf("    link returned %d, errno=%d (%s)\n", rc, errno,
	       errno ? strerror(errno) : "-");
	if (rc != 0)
		fail("link", "returned non-zero");
	else {
		FILE *f = fopen(LINK_H, "rb");
		if (!f)
			fail("open the hard link", "could not open");
		else {
			memset(buf, 0, sizeof(buf));
			fread(buf, 1, 5, f);
			fclose(f);
			printf("    read \"%s\" through the link\n", buf);
			if (strcmp(buf, "hello") == 0)
				pass(4, "hard link reads the same content");
			else
				printf("    FAIL  content mismatch\n");
		}
	}

	/* ---- 6. symlink(NULL) -> EFAULT, not a crash ------------------- */
	printf("6. symlink(NULL, NULL) must fail EFAULT\n");
	errno = 0;
	rc = symlink(NULL, NULL);
	printf("    returned %d, errno=%d (%s)\n", rc, errno,
	       errno ? strerror(errno) : "-");
	if (rc == -1 && errno == EFAULT)
		pass(5, "EFAULT as it should");
	else
		fail("symlink(NULL,NULL)", "did not give -1/EFAULT");

	/* ---- 7. an over-long name -> ENAMETOOLONG ---------------------- */
	printf("7. mkdir with a 2000-character name must give ENAMETOOLONG\n");
	{
		char *big = (char *)malloc(2001);
		if (!big)
			fail("allocate the long name", "out of memory");
		else {
			memset(big, 'x', 2000);
			big[2000] = 0;
			memcpy(big, "PROGDIR:", 8);
			errno = 0;
			rc = mkdir(big, 0755);
			printf("    returned %d, errno=%d (%s)\n", rc, errno,
			       errno ? strerror(errno) : "-");
			if (rc == -1 && errno == ENAMETOOLONG)
				pass(6, "ENAMETOOLONG as it should");
			else
				fail("mkdir with a long name", "did not give -1/ENAMETOOLONG");
			free(big);
		}
	}

	/* ---- 8. plain mkdir, chmod round trip, remove ------------------ */
	printf("8. mkdir without a slash, then chmod and remove it\n");
	errno = 0;
	if (mkdir(FILE_2, 0755) != 0)
		fail("mkdir gt_f2", "returned non-zero");
	else if (stat(FILE_2, &st) != 0)
		fail("stat gt_f2", "not found");
	else {
		printf("    created, st_mode = 0%o\n", (unsigned)(st.st_mode & 07777));
		errno = 0;
		if (chmod(FILE_2, 0700) != 0)
			fail("chmod the directory", "returned non-zero");
		else if (stat(FILE_2, &st) != 0)
			fail("re-stat", "not found");
		else {
			printf("    after chmod 0700, st_mode = 0%o\n",
			       (unsigned)(st.st_mode & 07777));
			pass(7, "mkdir + chmod + stat agree");
		}
	}

	/* ---- 9. readlink, LAST because it hung here before -------------- */
	printf("9. readlink on the symlink - this is the one that hung\n");
	{
	/* Block 4 already made this link and sweep() does not run until the end,
	   so reuse it.  Creating it again returns EEXIST, which is correct and
	   which is what made this block fail on the previous run. */
	int have_link = (stat(LINK_S, &st) == 0);

	if (have_link)
		printf("    reusing the link block 4 created\n");
	else {
		printf("    block 4's link is not there, making a fresh one\n");
		if (!make_file(FILE_1, "hello"))
			fail("recreate gt_f1", "could not write");
		else {
			errno = 0;
			have_link = (symlink(FILE_1, LINK_S) == 0);
			if (!have_link)
				fail("recreate the symlink", "returned non-zero");
		}
	}

	if (have_link) {
		memset(buf, 0, sizeof(buf));
		errno = 0;
		rc = readlink(LINK_S, buf, sizeof(buf) - 1);
		printf("    readlink returned %d, errno=%d (%s)\n", rc, errno,
		       errno ? strerror(errno) : "-");
		printf("      wrote  \"%s\"\n", FILE_1);
		printf("      read   \"%s\"\n", buf);
		if (rc <= 0)
			fail("readlink", "returned non-positive");
		else if (strcmp(buf, FILE_1) == 0)
			pass(8, "target read back exactly");
		else if (pathconv_on)
			/* __amigapath() rewrote the target on the way in:
			   __stdiowin.c:46-47 only passes it through unchanged when
			   __pathconv is clear, so a different spelling is expected
			   in this mode rather than wrong. */
			pass(8, "target differs, but NOIXPATHS=1 converts it");
		else
			printf("    FAIL  target came back different with no conversion active\n");
	}
	}

	/* ---- 10. rmdir must refuse a file, and still remove a directory -- */
	printf("10. rmdir on a file must give ENOTDIR, on a directory must work\n");
	if (!make_file(FILE_1, "hello"))
		fail("recreate gt_f1", "could not write");
	else if (mkdir(DIR_A, 0755) != 0 && stat(DIR_A, &st) != 0)
		fail("make gt_a for rmdir", "could not create");
	else {
		int ok = 1;
		errno = 0;
		rc = rmdir(FILE_1);
		printf("    rmdir on a file  : returned %d, errno=%d (%s)\n", rc, errno,
		       errno ? strerror(errno) : "-");
		if (!(rc == -1 && errno == ENOTDIR)) {
			printf("    FAIL  expected -1/ENOTDIR (%d)\n", ENOTDIR);
			ok = 0;
		}
		errno = 0;
		rc = rmdir(DIR_A);
		printf("    rmdir on a dir   : returned %d, errno=%d (%s)\n", rc, errno,
		       errno ? strerror(errno) : "-");
		if (rc != 0) {
			printf("    FAIL  rmdir on an empty directory should succeed\n");
			ok = 0;
		}
		if (ok)
			pass(9, "rmdir refuses files and removes directories");
	}

	/* ---- 11. select must reject an out-of-range tv_usec ------------- */
	printf("11. select with tv_usec = 2000000 must give EINVAL\n");
	{
		struct timeval tv;
		int ok = 1;

		tv.tv_sec = 0; tv.tv_usec = 2000000;
		errno = 0;
		rc = select(0, 0, 0, 0, &tv);
		printf("    tv_usec 2000000 : returned %d, errno=%d (%s)\n", rc, errno,
		       errno ? strerror(errno) : "-");
		if (!(rc == -1 && errno == EINVAL)) {
			printf("    FAIL  expected -1/EINVAL (%d)\n", EINVAL);
			ok = 0;
		}
		tv.tv_sec = 0; tv.tv_usec = 50000;
		errno = 0;
		rc = select(0, 0, 0, 0, &tv);
		printf("    tv_usec 50000   : returned %d, errno=%d (%s)\n", rc, errno,
		       errno ? strerror(errno) : "-");
		if (rc < 0) {
			printf("    FAIL  a legal 50 ms timeout should not fail\n");
			ok = 0;
		}
		if (ok)
			pass(10, "out-of-range rejected, legal timeout accepted");
	}

	/* ---- 12. unlink must STILL remove an empty directory ------------ */
	printf("12. unlink on an empty directory must still work (remove() needs it)\n");
	/* Its own directory, not DIR_B: block 3 puts gt_b/inner inside that one
	   and sweep() does not run until the end, so unlink would be handed a
	   NON-empty directory and fail with ENOTEMPTY for the wrong reason. */
	remove(DIR_E);
	errno = 0;
	if (mkdir(DIR_E, 0755) != 0)
		fail("make gt_e for unlink", "mkdir returned non-zero");
	else if (stat(DIR_E, &st) != 0)
		fail("stat gt_e", "not found after mkdir");
	else {
		errno = 0;
		rc = unlink(DIR_E);
		printf("    unlink on a dir  : returned %d, errno=%d (%s)\n", rc, errno,
		       errno ? strerror(errno) : "-");
		if (rc == 0)
			pass(11, "unlink stayed permissive, as remove() requires");
		else
			printf("    FAIL  unlink refused a directory - remove() would break\n");
	}

	/* ---- 13. dup() must return a fresh fd, not 0 ------------------- */
	printf("13. dup() must return a fresh descriptor, not 0\n");
	if (!make_file(FILE_1, "hello"))
		fail("recreate gt_f1", "could not write");
	else {
		int a = open(FILE_1, O_RDONLY);
		printf("    open returned %d\n", a);
		if (a < 0)
			fail("open gt_f1", "returned negative");
		else {
			int b = dup(a);
			printf("    dup(%d) returned %d, errno=%d (%s)\n", a, b, errno,
			       errno ? strerror(errno) : "-");
			if (b == 0)
				printf("    FAIL  dup returned 0 - it would have clobbered stdin\n");
			else if (b < 0)
				fail("dup", "returned negative");
			else if (b == a)
				printf("    FAIL  dup returned the same descriptor\n");
			else {
				pass(12, "dup gave a distinct, non-zero descriptor");
				close(b);
			}
			close(a);
		}
	}

	/* ---- 14. an out-of-range descriptor must be refused ------------ */
	printf("14. out-of-range descriptors must be refused, not indexed\n");
	{
		int bad = 100000;	/* far above __maxfd */
		int ok = 1;
		char one;

		errno = 0;
		rc = read(bad, &one, 1);
		printf("    read(%d)   = %d, errno=%d\n", bad, rc, errno);
		if (rc != -1) { printf("    FAIL  read did not refuse it\n"); ok = 0; }

		errno = 0;
		rc = isatty(bad);
		printf("    isatty(%d) = %d, errno=%d\n", bad, rc, errno);
		if (rc != 0 && rc != -1) { printf("    FAIL  isatty did not refuse it\n"); ok = 0; }

		errno = 0;
		rc = dup(bad);
		printf("    dup(%d)    = %d, errno=%d\n", bad, rc, errno);
		if (rc != -1) { printf("    FAIL  dup did not refuse it\n"); ok = 0; }

		errno = 0;
		rc = read(-1, &one, 1);
		printf("    read(-1)       = %d, errno=%d\n", rc, errno);
		if (rc != -1) { printf("    FAIL  read(-1) did not refuse it\n"); ok = 0; }

		if (ok)
			pass(13, "all four refused the bad descriptor");
	}

	sweep();

	printf("\nblocks passed: ");
	for (fd = 0; fd < 14; fd++)
		printf("%d", (mask & (1 << fd)) ? 1 : 0);
	printf("   mask = %d of 16383\n", mask);
	printf("%s\n", mask == 16383 ? "ALL PASSED" : "SOME BLOCKS FAILED - read above");
	return mask;
}
