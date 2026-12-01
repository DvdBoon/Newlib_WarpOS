/*
 * protest - does a cleared write bit actually deny writing on this platform?
 *
 * Reads the chain that libgloss/warpos implements:
 *   chmod.c:21   -> prot.c:56 __set_prot -> SetProtection(__mode2prot(mode))
 *   stat.c:24    -> __stdiowin.c:168 __mystat -> st_mode from fib_Protection
 *   open.c:154   Examine() fills fib, but fib_Protection is never consulted
 *
 * Exit code is a verdict:
 *   0  protection enforced end to end
 *   1  the bit persists, but fopen/open ignore it   (open.c is the fix site)
 *   2  the bit does not persist                     (patching open changes nothing)
 *   3  mixed / inconsistent
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/types.h>
#include <sys/stat.h>

#define PATH "PROGDIR:protest.tmp"

static int  bit_persisted  = -1;   /* did chmod 0444 clear S_IWUSR in stat?   */
static int  fopen_rw_ok    = -1;   /* did fopen(,"r+b") succeed anyway?       */
static int  write_ok       = -1;   /* did a write through it succeed?         */
static int  open_wronly_ok = -1;   /* did open(,O_WRONLY) succeed?            */
static int  access_w_ok    = -1;   /* what did access(,W_OK) say?             */
static int  bit_restored   = -1;   /* did chmod 0644 put the bit back?        */

static void show_mode(const char *tag, mode_t m)
{
	printf("    %s st_mode = 0%o   S_IWUSR=%d S_IWGRP=%d S_IWOTH=%d  S_IRUSR=%d\n",
	       tag, (unsigned)(m & 07777),
	       (m & S_IWUSR) ? 1 : 0, (m & S_IWGRP) ? 1 : 0,
	       (m & S_IWOTH) ? 1 : 0, (m & S_IRUSR) ? 1 : 0);
}

int main(void)
{
	struct stat st0, st1, st2;
	FILE *f;
	int fd, rc;
	int verdict;

	printf("protest - write-permission probe, file is %s\n\n", PATH);

	/* ---- 1. create the file ---------------------------------------- */
	printf("1. create and write 16 bytes\n");
	errno = 0;
	f = fopen(PATH, "wb");
	if (!f) {
		printf("    FAILED to create: errno=%d (%s)\n", errno, strerror(errno));
		return 3;
	}
	if (fwrite("0123456789abcdef", 1, 16, f) != 16)
		printf("    short write: errno=%d (%s)\n", errno, strerror(errno));
	fclose(f);
	printf("    created\n");

	/* ---- 2. baseline stat ------------------------------------------ */
	printf("2. stat before chmod\n");
	errno = 0;
	if (stat(PATH, &st0) != 0) {
		printf("    stat FAILED: errno=%d (%s)\n", errno, strerror(errno));
		return 3;
	}
	show_mode("before:", st0.st_mode);
	printf("    size = %ld\n", (long)st0.st_size);

	/* ---- 3. chmod 0444 --------------------------------------------- */
	printf("3. chmod(0444)\n");
	errno = 0;
	rc = chmod(PATH, 0444);
	printf("    chmod returned %d, errno=%d (%s)\n", rc, errno,
	       rc == 0 ? "-" : strerror(errno));

	/* ---- 4. does stat read the cleared bit back? ------------------- */
	printf("4. stat after chmod - this is the key measurement\n");
	errno = 0;
	if (stat(PATH, &st1) != 0) {
		printf("    stat FAILED: errno=%d (%s)\n", errno, strerror(errno));
		bit_persisted = -1;
	} else {
		show_mode("after: ", st1.st_mode);
		bit_persisted = (st1.st_mode & S_IWUSR) ? 0 : 1;
		printf("    S_IWUSR cleared in stat: %s\n",
		       bit_persisted ? "YES - SetProtection persisted"
		                     : "NO  - the bit did not stick");
	}

	/* ---- 5. exactly what libFLAC does ----------------------------- */
	printf("5. fopen(\"r+b\") - metadata_iterators.c:449 does this\n");
	errno = 0;
	f = fopen(PATH, "r+b");
	fopen_rw_ok = (f != NULL);
	printf("    fopen returned %s, errno=%d (%s)\n",
	       f ? "a stream" : "NULL", errno, f ? "-" : strerror(errno));

	/* ---- 6. and can it actually write? ---------------------------- */
	printf("6. write one byte through that stream\n");
	if (f) {
		errno = 0;
		rc = (fwrite("X", 1, 1, f) == 1);
		if (rc)
			rc = (fflush(f) == 0);
		write_ok = rc;
		printf("    write+flush %s, errno=%d (%s)\n",
		       rc ? "SUCCEEDED" : "failed", errno, rc ? "-" : strerror(errno));
		fclose(f);
	} else {
		printf("    skipped, no stream\n");
		write_ok = -1;
	}

	/* ---- 7. the raw syscall libgloss implements -------------------- */
	printf("7. open(O_WRONLY) - open.c:122 _open_fp\n");
	errno = 0;
	fd = open(PATH, O_WRONLY);
	open_wronly_ok = (fd >= 0);
	printf("    open returned %d, errno=%d (%s)\n", fd, errno,
	       fd >= 0 ? "-" : strerror(errno));
	if (fd >= 0)
		close(fd);

	/* ---- 8. access(W_OK), which also tests access.c:29 ------------ */
	printf("8. access(W_OK) and access(R_OK)\n");
	errno = 0;
	rc = access(PATH, W_OK);
	access_w_ok = (rc == 0);
	printf("    access(W_OK) = %d, errno=%d (%s)\n", rc, errno,
	       rc == 0 ? "-" : strerror(errno));
	errno = 0;
	rc = access(PATH, R_OK);
	printf("    access(R_OK) = %d, errno=%d (%s)\n", rc, errno,
	       rc == 0 ? "-" : strerror(errno));

	/* ---- 9. restore, and check the bit comes back ----------------- */
	printf("9. chmod(0644) and stat again\n");
	errno = 0;
	rc = chmod(PATH, 0644);
	printf("    chmod returned %d, errno=%d (%s)\n", rc, errno,
	       rc == 0 ? "-" : strerror(errno));
	errno = 0;
	if (stat(PATH, &st2) != 0) {
		printf("    stat FAILED: errno=%d (%s)\n", errno, strerror(errno));
		bit_restored = -1;
	} else {
		show_mode("restored:", st2.st_mode);
		bit_restored = (st2.st_mode & S_IWUSR) ? 1 : 0;
		printf("    S_IWUSR back: %s\n", bit_restored ? "YES" : "NO");
	}

	/* ---- 10. clean up and report ---------------------------------- */
	printf("10. remove the file\n");
	errno = 0;
	rc = remove(PATH);
	printf("    remove returned %d, errno=%d (%s)\n", rc, errno,
	       rc == 0 ? "-" : strerror(errno));

	printf("\nsummary\n");
	printf("  cleared bit visible to stat : %s\n",
	       bit_persisted == 1 ? "yes" : bit_persisted == 0 ? "no" : "unknown");
	printf("  fopen(\"r+b\") on it         : %s\n",
	       fopen_rw_ok == 1 ? "succeeded" : "failed");
	printf("  write through it            : %s\n",
	       write_ok == 1 ? "succeeded" : write_ok == 0 ? "failed" : "not tried");
	printf("  open(O_WRONLY) on it        : %s\n",
	       open_wronly_ok == 1 ? "succeeded" : "failed");
	printf("  access(W_OK) on it          : %s\n",
	       access_w_ok == 1 ? "said writable" : "said not writable");
	printf("  bit restored by chmod 0644  : %s\n",
	       bit_restored == 1 ? "yes" : bit_restored == 0 ? "no" : "unknown");

	if (bit_persisted == 1 && !fopen_rw_ok && !open_wronly_ok)
		verdict = 0;                       /* enforced end to end */
	else if (bit_persisted == 1 && (fopen_rw_ok || open_wronly_ok))
		verdict = 1;                       /* bit sticks, open ignores it */
	else if (bit_persisted == 0)
		verdict = 2;                       /* bit does not stick */
	else
		verdict = 3;

	printf("\nverdict %d: %s\n", verdict,
	       verdict == 0 ? "protection is enforced; the test's assumption holds here" :
	       verdict == 1 ? "the bit persists but open/fopen ignore it - open.c:155 is the fix" :
	       verdict == 2 ? "SetProtection did not stick; patching open would change nothing" :
	                      "mixed result, read the blocks above");
	return verdict;
}
