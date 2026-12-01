/*
 * accesstest - exercises the two libgloss fixes of 30 Nov 2026:
 *
 *   access.c:29  tested  mode & (O_WRONLY|O_RDWR)  although access() takes
 *                R_OK(4)/W_OK(2)/X_OK(1).  O_WRONLY|O_RDWR is 3, so X_OK(1)
 *                read as a write request, and the check was an ACCESS_WRITE
 *                Lock -- "can I lock this exclusively", not "am I permitted".
 *                Now: ACCESS_READ lock, Examine, and __prot2mode(), the same
 *                conversion stat() reports through __mystat().
 *
 *   rename.c:45  SetProtection(to_dos,0) cleared the target's protection to
 *                force a delete and never put it back when the delete failed
 *                anyway, so a failed rename silently left someone else's file
 *                with everything permitted.  Now the protection is saved first
 *                and restored on failure, and IoErr() is captured before
 *                SetProtection can overwrite it.
 *
 * Nine blocks, each printing as it finishes.  Exit code is a bitmask of the
 * blocks that passed, so 511 means all nine.
 *
 * Block 9 is the one that matters most and it reports its errno, because which
 * DOS error a protected non-empty directory gives first is not documented:
 * whichever path runs, the protection must come back unchanged.
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/types.h>
#include <sys/stat.h>

#pragma pack(push,2)
#include <dos/dos.h>
#include <dos/dosextens.h>
#include <proto/dos.h>
#pragma pack(pop)

#define F_RO    "PROGDIR:at_ro"     /* chmod 0444 */
#define F_RW    "PROGDIR:at_rw"     /* chmod 0644 */
#define F_RX    "PROGDIR:at_rx"     /* chmod 0744 */
#define F_SRC   "PROGDIR:at_src"
#define F_DST   "PROGDIR:at_dst"
#define F_GONE  "PROGDIR:at_nothing_here"
#define D_PROT  "PROGDIR:at_pd"     /* protected, non-empty */

static int mask = 0;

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

/* the AmigaOS protection word, which stat() cannot show: it loses the D bit */
static int get_prot(const char *name, unsigned long *out)
{
	struct FileInfoBlock *fib;
	BPTR lock;
	int ok = 0;

	if ((fib = (struct FileInfoBlock *)AllocDosObject(DOS_FIB, NULL)) == NULL)
		return 0;
	if ((lock = Lock((char *)name, ACCESS_READ)) != 0l) {
		if (Examine(lock, fib)) {
			*out = fib->fib_Protection;
			ok = 1;
		}
		UnLock(lock);
	}
	FreeDosObject(DOS_FIB, fib);
	return ok;
}

static void sweep(void)
{
	SetProtection((char *)D_PROT, 0);
	remove(D_PROT "/inner");
	remove(D_PROT);
	remove(F_RO);
	remove(F_RW);
	remove(F_RX);
	remove(F_SRC);
	remove(F_DST);
}

int main(void)
{
	struct stat st;
	unsigned long p0, p1;
	int rc, ok, i;

	printf("accesstest - access() permission bits and rename()'s protection restore\n\n");
	sweep();

	/* ---------------------------------------------------------------- 1 */
	printf("1. access(F_OK): exists, and does not exist\n");
	{
		ok = 1;
		if (!make_file(F_RW, "hello")) {
			fail("setup", "could not create the file");
			ok = 0;
		} else {
			errno = 0;
			rc = access(F_RW, F_OK);
			printf("    access(at_rw, F_OK)        = %d, errno=%d\n", rc, errno);
			if (rc != 0) { fail("F_OK", "said an existing file is absent"); ok = 0; }

			errno = 0;
			rc = access(F_GONE, F_OK);
			printf("    access(at_nothing, F_OK)   = %d, errno=%d\n", rc, errno);
			if (rc != -1) { fail("F_OK", "said a missing file exists"); ok = 0; }
		}
		if (ok) pass(0, "F_OK answers existence both ways");
	}

	/* ---------------------------------------------------------------- 2 */
	printf("2. access(R_OK) on a readable file\n");
	{
		chmod(F_RW, 0644);
		errno = 0;
		rc = access(F_RW, R_OK);
		printf("    chmod 0644, access(R_OK)   = %d, errno=%d\n", rc, errno);
		if (rc == 0) pass(1, "R_OK on 0644 is permitted");
		else fail("R_OK", "refused a readable file");
	}

	/* ---------------------------------------------------------------- 3 */
	printf("3. access(W_OK) on a READ-ONLY file  <-- the measured bug\n");
	{
		ok = 1;
		if (!make_file(F_RO, "ro")) { fail("setup", "no file"); ok = 0; }
		else {
			chmod(F_RO, 0444);
			if (stat(F_RO, &st) != 0) { fail("setup", "stat failed"); ok = 0; }
			else printf("    chmod 0444, stat says mode %04o\n",
			            (unsigned)(st.st_mode & 0777));
			errno = 0;
			rc = access(F_RO, W_OK);
			printf("    access(W_OK)               = %d, errno=%d\n", rc, errno);
			if (rc != -1) {
				fail("W_OK", "called a read-only file writable - the old bug");
				ok = 0;
			} else if (errno != EACCES) {
				printf("    note: refused, but errno is %d not EACCES(%d)\n",
				       errno, EACCES);
			}
		}
		if (ok) pass(2, "W_OK refuses a 0444 file");
	}

	/* ---------------------------------------------------------------- 4 */
	printf("4. access(W_OK) on a writable file\n");
	{
		chmod(F_RW, 0644);
		errno = 0;
		rc = access(F_RW, W_OK);
		printf("    chmod 0644, access(W_OK)   = %d, errno=%d\n", rc, errno);
		if (rc == 0) pass(3, "W_OK on 0644 is permitted");
		else fail("W_OK", "refused a writable file");
	}

	/* ---------------------------------------------------------------- 5 */
	printf("5. access(X_OK): used to ask for a WRITE lock\n");
	{
		ok = 1;
		chmod(F_RO, 0444);
		errno = 0;
		rc = access(F_RO, X_OK);
		printf("    chmod 0444, access(X_OK)   = %d, errno=%d\n", rc, errno);
		if (rc != -1) { fail("X_OK", "called a non-executable file executable"); ok = 0; }

		if (!make_file(F_RX, "rx")) { fail("setup", "no file"); ok = 0; }
		else {
			chmod(F_RX, 0744);
			errno = 0;
			rc = access(F_RX, X_OK);
			printf("    chmod 0744, access(X_OK)   = %d, errno=%d\n", rc, errno);
			if (rc != 0) { fail("X_OK", "refused an executable file"); ok = 0; }
		}
		if (ok) pass(4, "X_OK follows the execute bit, not the write bit");
	}

	/* ---------------------------------------------------------------- 6 */
	printf("6. access() and stat() agree on the same object\n");
	{
		static const int modes[4] = { 0444, 0644, 0744, 0700 };
		ok = 1;
		for (i = 0; i < 4; i++) {
			int want_r, want_w, want_x, got_r, got_w, got_x;

			chmod(F_RW, modes[i]);
			if (stat(F_RW, &st) != 0) { fail("stat", "failed"); ok = 0; break; }
			want_r = (st.st_mode & 0400) ? 0 : -1;
			want_w = (st.st_mode & 0200) ? 0 : -1;
			want_x = (st.st_mode & 0100) ? 0 : -1;
			got_r = access(F_RW, R_OK) == 0 ? 0 : -1;
			got_w = access(F_RW, W_OK) == 0 ? 0 : -1;
			got_x = access(F_RW, X_OK) == 0 ? 0 : -1;
			printf("    chmod %04o -> stat %04o  r/w/x stat %d%d%d  access %d%d%d\n",
			       (unsigned)modes[i], (unsigned)(st.st_mode & 0777),
			       want_r == 0, want_w == 0, want_x == 0,
			       got_r == 0, got_w == 0, got_x == 0);
			if (want_r != got_r || want_w != got_w || want_x != got_x) {
				printf("    FAIL  they disagree at %04o\n", (unsigned)modes[i]);
				ok = 0;
			}
		}
		if (ok) pass(5, "access() matches stat() at all four modes");
	}

	/* ---------------------------------------------------------------- 7 */
	printf("7. access(W_OK) while the file is OPEN  <-- the lock-vs-permission half\n");
	{
		FILE *held;

		chmod(F_RW, 0644);
		held = fopen(F_RW, "r+b");
		if (!held) {
			fail("setup", "could not hold the file open");
		} else {
			errno = 0;
			rc = access(F_RW, W_OK);
			printf("    file open, access(W_OK)    = %d, errno=%d\n", rc, errno);
			fclose(held);
			if (rc == 0)
				pass(6, "permission, not exclusivity: an open file is still writable");
			else
				fail("W_OK", "refused because the file was open - the old ACCESS_WRITE lock");
		}
	}

	/* ---------------------------------------------------------------- 8 */
	printf("8. rename(): a plain rename, and a name that is too long\n");
	{
		char huge[2100];

		ok = 1;
		remove(F_DST);
		if (!make_file(F_SRC, "payload")) { fail("setup", "no source"); ok = 0; }
		else {
			errno = 0;
			rc = rename(F_SRC, F_DST);
			printf("    rename(at_src -> at_dst)   = %d, errno=%d\n", rc, errno);
			if (rc != 0) { fail("rename", "a plain rename failed"); ok = 0; }
			else if (access(F_DST, F_OK) != 0) {
				fail("rename", "the destination is not there"); ok = 0;
			}
		}
		memset(huge, 'x', sizeof(huge) - 1);
		huge[sizeof(huge) - 1] = '\0';
		errno = 0;
		rc = rename(F_DST, huge);
		printf("    rename(-> 2099 chars)      = %d, errno=%d (want %d ENAMETOOLONG)\n",
		       rc, errno, ENAMETOOLONG);
		if (rc != -1 || errno != ENAMETOOLONG) {
			fail("rename", "did not refuse an over-long name"); ok = 0;
		}
		if (ok) pass(7, "rename works, and refuses an over-long name");
	}

	/* ---------------------------------------------------------------- 9 */
	printf("9. rename() over a PROTECTED NON-EMPTY directory  <-- the fix\n");
	{
		ok = 1;
		if (mkdir(D_PROT, 0755) != 0) {
			fail("setup", "could not create the directory");
			ok = 0;
		} else if (!make_file(D_PROT "/inner", "keeps it non-empty")) {
			fail("setup", "could not fill the directory");
			ok = 0;
		} else if (!SetProtection((char *)D_PROT, FIBF_DELETE)) {
			fail("setup", "SetProtection(FIBF_DELETE) failed");
			ok = 0;
		} else if (!get_prot(D_PROT, &p0)) {
			fail("setup", "could not read the protection back");
			ok = 0;
		} else {
			printf("    protection before          = 0x%lx (FIBF_DELETE=0x%lx)\n",
			       p0, (unsigned long)FIBF_DELETE);

			if (!make_file(F_SRC, "payload2")) {
				fail("setup", "no source"); ok = 0;
			} else {
				errno = 0;
				rc = rename(F_SRC, D_PROT);
				printf("    rename(at_src -> at_pd)    = %d, errno=%d %s\n",
				       rc, errno, errno ? strerror(errno) : "-");
				if (rc != -1) {
					fail("rename", "it claims to have replaced a non-empty directory");
					ok = 0;
				}
				if (!get_prot(D_PROT, &p1)) {
					fail("check", "could not read the protection after");
					ok = 0;
				} else {
					printf("    protection after           = 0x%lx\n", p1);
					if (p1 != p0) {
						printf("    FAIL  protection changed 0x%lx -> 0x%lx:"
						       " a failed rename stripped it\n", p0, p1);
						ok = 0;
					}
				}
				if (errno == ENOTEMPTY)
					printf("    (errno ENOTEMPTY: the forced-delete path ran and"
					       " err was carried past SetProtection)\n");
				else
					printf("    (errno is not ENOTEMPTY, so DOS refused before the"
					       " forced-delete path - the restore is untested here)\n");
			}
		}
		if (ok) pass(8, "a failed rename left the target's protection intact");
	}

	sweep();

	printf("\nblocks passed: ");
	for (i = 0; i < 9; i++)
		printf("%d", (mask & (1 << i)) ? 1 : 0);
	printf("   mask = %d of 511\n", mask);
	printf("%s\n", mask == 511 ? "ALL PASSED" : "SOME BLOCKS FAILED - read above");
	return mask;
}
