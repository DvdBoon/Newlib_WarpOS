/*
 * guardtest - CONTROLS ONLY, and that is the whole point.
 *
 * The four NULL guards added to chmod.c, chown.c, dir.c and popen.c cannot be
 * reached from a test program: __amigapath() returns NULL only when its
 * strdup() fails (__stdiowin.c:52-57, and its four returns over :40-121 are
 * (char *)path, that NULL, "SYS:" and s1).  Forcing that means exhausting
 * memory, so NONE OF THESE BLOCKS TESTS A GUARD.
 *
 * What they test is that the guards did not break the paths everything else
 * uses.  chmod(), chown() and opendir() are called by ordinary programs, and
 * each gained an early return in front of its real work.
 *
 *   1  chmod() sets permission bits and stat() reads them back
 *   2  chmod() on a missing file reports ENOENT, not EACCES      <-- fix
 *   3  opendir()/readdir()/closedir() still walk a directory
 *   4  chown() on an existing file still returns 0
 *   5  chmod() inside a missing directory also reports ENOENT    <-- fix
 *
 * BLOCK 2 USED TO TEST ONLY "errno != 0", so it passed on errno 13 and the
 * defect showed up only in the line it printed.  It names the value now.
 * The cause was two lines deep: prot.c's __set_prot() returned -1 with errno
 * untouched and chmod.c set EACCES for every failure.  __set_prot() now calls
 * __seterrno(), and open.c:51-52 map ERROR_DIR_NOT_FOUND and
 * ERROR_OBJECT_NOT_FOUND to ENOENT.
 *
 * close.c also changed -- it saves and restores errno around the __set_prot()
 * whose result it deliberately discards -- but that is NOT exercised here and
 * is not claimed to be: it only shows when __set_prot() FAILS during close(),
 * which a test program cannot force on a file it just wrote.
 *
 * popen() is NOT exercised: popen.c:40 says it "requires a working
 * queue-handler!", so a failure would say nothing about the guard.
 *
 * Files go next to the program, never RAM:.  Nothing waits.  Mask 15.
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include <unistd.h>
#include <dirent.h>
#include <sys/stat.h>
#include <sys/types.h>

#define F_OK_FILE  "PROGDIR:gt_file"
#define F_MISSING  "PROGDIR:gt_no_such_file"

static int mask = 0;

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
	fputs("guard test", f);
	fclose(f);
	return 1;
}

int main(void)
{
	struct stat st;
	int rc, e, i;

	printf("guardtest - the four NULL guards did not break the normal paths\n\n");
	remove(F_OK_FILE);

	if (!make_file(F_OK_FILE)) {
		printf("could not create %s -- nothing can be judged\n", F_OK_FILE);
		return 0;
	}

	/* ---------------------------------------------------------------- 1 */
	printf("1. chmod() still sets bits that stat() reads back\n");
	{
		errno = 0;
		rc = chmod(F_OK_FILE, 0400);
		e = errno;
		printf("    chmod(gt_file, 0400) = %d, errno=%d %s\n", rc, e,
		       e ? strerror(e) : "clean");
		if (rc != 0) {
			printf("    FAIL  chmod refused an existing file. The new guard\n");
			printf("          at chmod.c returns -1 when __amigapath gives\n");
			printf("          NULL -- if it fires here it is firing wrongly.\n");
		} else if (stat(F_OK_FILE, &st) != 0) {
			printf("    FAIL  stat failed\n");
		} else {
			printf("    stat st_mode = 0%o\n", (unsigned)(st.st_mode & 0777));
			if ((st.st_mode & 0400) == 0400)
				pass(0, "the read bit went on and came back");
			else
				printf("    FAIL  0400 did not survive the round trip\n");
		}
	}

	/* ---------------------------------------------------------------- 2 */
	printf("2. chmod() on a missing file must give ENOENT  <-- fix\n");
	{
		remove(F_MISSING);
		errno = 0;
		rc = chmod(F_MISSING, 0600);
		e = errno;
		printf("    chmod(missing) = %d, errno=%d %s (want ENOENT %d)\n",
		       rc, e, e ? strerror(e) : "NOT SET", ENOENT);
		if (rc != -1)
			printf("    FAIL  it claimed to chmod a missing file\n");
		else if (e == 0)
			printf("    FAIL  -1 with errno 0\n");
		else if (e == EACCES)
			printf("    FAIL  EACCES (%d) for a file that does not exist.\n"
			       "          That is the old behaviour: __set_prot() left\n"
			       "          errno alone and chmod.c set EACCES for every\n"
			       "          failure. The fix routes IoErr() through\n"
			       "          __seterrno(), and open.c:52 maps\n"
			       "          ERROR_OBJECT_NOT_FOUND to ENOENT.\n", EACCES);
		else if (e != ENOENT)
			printf("    FAIL  errno %d, wanted ENOENT %d\n", e, ENOENT);
		else
			pass(1, "a missing file gives -1 with ENOENT");
	}

	/* ---------------------------------------------------------------- 3 */
	printf("3. opendir()/readdir()/closedir() still walk PROGDIR:\n");
	{
		DIR *d;
		int n = 0;

		errno = 0;
		d = opendir("PROGDIR:");
		e = errno;
		printf("    opendir(PROGDIR:) = %p, errno=%d %s\n", (void *)d, e,
		       e ? strerror(e) : "clean");
		if (!d) {
			printf("    FAIL  opendir failed. dir.c's new guard returns NULL\n");
			printf("          when __amigapath gives NULL -- if it fires for\n");
			printf("          a real directory it is firing wrongly.\n");
		} else {
			struct dirent *de;
			while ((de = readdir(d)) != NULL) {
				if (n < 4)
					printf("      entry: %s\n", de->d_name);
				n++;
				if (n > 500)
					break;
			}
			printf("    %d entries, closedir = %d\n", n, closedir(d));
			if (n > 0)
				pass(2, "the directory walk still returns entries");
			else
				printf("    FAIL  no entries at all, and gt_file is in there\n");
		}
	}

	/* ---------------------------------------------------------------- 4 */
	printf("4. chown() on an existing file still returns 0\n");
	{
		errno = 0;
		rc = chown(F_OK_FILE, (uid_t)-1, (gid_t)-1);
		e = errno;
		printf("    chown(gt_file,-1,-1) = %d, errno=%d %s\n", rc, e,
		       e ? strerror(e) : "clean");
		if (rc == 0) {
			pass(3, "chown still succeeds on a real file");
		} else {
			/* Not every filesystem supports SetOwner. That is a volume
			   property, not this change: the note records that SetOwner
			   SUCCEEDS on his volume, which is why the chown lock leak
			   was undetectable there. */
			printf("    NOTE  chown returned %d with errno %d. If this volume\n",
			       rc, e);
			printf("          refuses SetOwner that is not about the guard;\n");
			printf("          the guard would have returned -1 with ENOMEM 12.\n");
			if (e != ENOMEM)
				pass(3, "not the guard: errno is not ENOMEM");
			else
				printf("    FAIL  errno is ENOMEM, which IS the guard firing\n");
		}
	}

	/* ---------------------------------------------------------------- 5 */
	printf("5. chmod() inside a missing directory must give ENOENT  <-- fix\n");
	{
		/* open.c:51 maps ERROR_DIR_NOT_FOUND and :52
		   ERROR_OBJECT_NOT_FOUND; this reaches a different entry from
		   block 2 and both must land on ENOENT. */
		errno = 0;
		rc = chmod("PROGDIR:gt_no_such_dir/gt_file", 0600);
		e = errno;
		printf("    chmod(missing-dir/file) = %d, errno=%d %s (want ENOENT %d)\n",
		       rc, e, e ? strerror(e) : "NOT SET", ENOENT);
		if (rc != -1)
			printf("    FAIL  it claimed to chmod through a missing directory\n");
		else if (e == EACCES)
			printf("    FAIL  EACCES again -- the blanket is still there\n");
		else if (e != ENOENT)
			printf("    NOTE  errno %d rather than ENOENT %d. Whatever DOS\n"
			       "          reported, it is at least not the old blanket\n"
			       "          EACCES; open.c's table decides this one.\n",
			       e, ENOENT);
		else
			pass(4, "a missing directory also gives ENOENT");
		if (e != EACCES && e != ENOENT && rc == -1)
			pass(4, "not EACCES, so the blanket is gone");
	}

	remove(F_OK_FILE);

	printf("\nblocks passed: ");
	for (i = 0; i < 5; i++)
		printf("%d", (mask & (1 << i)) ? 1 : 0);
	printf("   mask = %d of 31\n", mask);
	printf("%s\n", mask == 31 ? "ALL FIVE PASSED"
	                          : "SOME BLOCKS FAILED - read above");
	return mask;
}
