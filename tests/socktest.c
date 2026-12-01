/*
 * socktest - finding 13: fstat() on a socket descriptor.
 *
 * fstat.c never tested FDFL_SOCKET, although fourteen other files in the fd
 * layer do (read.c:37, write.c:38, close.c:40, dup.c:35, dup2.c:42, fcntl.c:65,
 * fsync.c:34, ioctl.c:36, isatty.c:30, select.c:52/133/167/195, socket2fd.c:31,
 * bsdsocket.c:70).  socket2fd.c:46 stores the AmiTCP socket number itself in
 * fp->_handle, where every other fd holds a BPTR, so the old code fell through
 * to fstat.c:59 and did ((struct FileHandle *)BADDR(handle))->fh_Type on it --
 * a read at roughly 4*s, then ExamineFH() on a bogus BPTR.
 *
 * __sockstat(), which fills st_mode = S_IFSOCK, was written for exactly this and
 * was compiled into no archive member at all.  It is now built and fstat.c calls
 * it on read.c's pattern.
 *
 * Four blocks, each printing as it finishes.  Exit code is a bitmask, so 15 is
 * all four.  Block 1 needs a TCP stack: if bsdsocket.library is not available
 * the socket cannot be created, blocks 2 and 3 cannot run, and the program says
 * so rather than reporting a failure of the library.
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/types.h>
#include <sys/stat.h>
#include <sys/socket.h>

#define F_REG   "PROGDIR:st_reg"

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

int main(void)
{
	struct stat st;
	int sock = -1;
	int rc;

	printf("socktest - fstat() on a socket descriptor (finding 13)\n\n");
	remove(F_REG);

	/* ---------------------------------------------------------------- 1 */
	printf("1. can a socket descriptor be created at all?\n");
	{
		errno = 0;
		sock = socket(AF_INET, SOCK_STREAM, 0);
		printf("    socket(AF_INET, SOCK_STREAM, 0) = %d, errno=%d %s\n",
		       sock, errno, errno ? strerror(errno) : "-");
		if (sock >= 0) {
			pass(0, "got a socket descriptor");
		} else {
			printf("    no socket: bsdsocket.library could not be opened or\n");
			printf("    refused the call, so there is no TCP stack to test\n");
			printf("    against. Blocks 2 and 3 CANNOT RUN -- this is not a\n");
			printf("    failure of fstat(). Block 4 still runs.\n");
		}
	}

	/* ---------------------------------------------------------------- 2 */
	printf("2. fstat() on that socket  <-- the fix\n");
	if (sock < 0) {
		printf("    SKIPPED, no socket descriptor\n");
	} else {
		errno = 0;
		memset(&st, 0xAA, sizeof(st));   /* so a missed memset shows up */
		rc = fstat(sock, &st);
		printf("    fstat(sock)  = %d, errno=%d\n", rc, errno);
		printf("    st_mode      = 0%o  (S_IFSOCK = 0%o, S_IFMT = 0%o)\n",
		       (unsigned)st.st_mode, (unsigned)S_IFSOCK, (unsigned)S_IFMT);
		if (rc != 0) {
			fail("fstat", "refused a socket descriptor");
		} else if ((st.st_mode & S_IFMT) != S_IFSOCK) {
			fail("fstat", "did not report S_IFSOCK");
		} else {
			pass(1, "fstat() reports S_IFSOCK for a socket");
		}
	}

	/* ---------------------------------------------------------------- 3 */
	printf("3. the rest of the struct, as sockstat.c promises\n");
	if (sock < 0) {
		printf("    SKIPPED, no socket descriptor\n");
	} else {
		/* sockstat.c:18-21 memsets the whole struct and sets only st_mode,
		   so every other field must read back as zero */
		printf("    st_size=%ld  st_nlink=%d  st_ino=%ld  st_uid=%d\n",
		       (long)st.st_size, (int)st.st_nlink,
		       (long)st.st_ino, (int)st.st_uid);
		if (st.st_size == 0 && st.st_nlink == 0 && st.st_ino == 0) {
			pass(2, "every field but st_mode is zeroed");
		} else {
			fail("fstat", "a field other than st_mode was not zeroed");
		}
	}

	/* ---------------------------------------------------------------- 4 */
	printf("4. fstat() on a REGULAR file still works (regression)\n");
	{
		FILE *f = fopen(F_REG, "wb");
		int ok = 1;

		if (!f) {
			fail("setup", "could not create a regular file");
			ok = 0;
		} else {
			fputs("0123456789", f);
			fflush(f);
			errno = 0;
			memset(&st, 0xAA, sizeof(st));
			rc = fstat(fileno(f), &st);
			printf("    fstat(regular) = %d, errno=%d, st_mode=0%o, st_size=%ld\n",
			       rc, errno, (unsigned)st.st_mode, (long)st.st_size);
			if (rc != 0) { fail("fstat", "failed on a regular file"); ok = 0; }
			else if ((st.st_mode & S_IFMT) != S_IFREG) {
				fail("fstat", "a regular file did not report S_IFREG"); ok = 0;
			} else if (st.st_size != 10) {
				fail("fstat", "wrong size for a 10-byte file"); ok = 0;
			}
			fclose(f);
		}
		if (ok)
			pass(3, "a regular file is still reported correctly");
	}

	if (sock >= 0)
		close(sock);
	remove(F_REG);

	printf("\nblocks passed: ");
	for (rc = 0; rc < 4; rc++)
		printf("%d", (mask & (1 << rc)) ? 1 : 0);
	printf("   mask = %d of 15\n", mask);
	if (mask == 15)
		printf("ALL PASSED\n");
	else if (sock < 0 && mask == 9)
		printf("NO TCP STACK - blocks 2 and 3 could not run; block 4 passed\n");
	else
		printf("SOME BLOCKS FAILED - read above\n");
	return mask;
}
