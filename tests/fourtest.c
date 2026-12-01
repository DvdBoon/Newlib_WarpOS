/*
 * fourtest - the four libgloss fixes of 30 Nov 2026, found by enumerating two
 * populations rather than by noticing them one at a time.
 *
 *   lseek.c      Seek(fp->_handle, ...) with no FDFL_SOCKET or FDFL_DIRLOCK
 *                test, although _handle holds an AmiTCP socket number for a
 *                socket (socket2fd.c:46) and a Lock for a directory.
 *                Now ESPIPE / EBADF, on read.c:37-57's pattern.
 *   ftruncate.c  SetFileSize(fp->_handle, ...), same two guards missing.
 *                Now EINVAL for both.
 *   mkdir.c:54   chmod(dos_name, mode) with no umask, while open.c:205 masks
 *                via __get_masked_prot.  POSIX says mkdir's mode is modified by
 *                the creation mask.  Now masked with the same helper.
 *   truncate.c   passed the raw POSIX path to Open() with no __amigapath()
 *                conversion, and returned -1 leaving errno untouched.  Now
 *                converts (copied out of the static buffer) and __seterrno()s.
 *
 * Six blocks, each printing as it finishes.  Exit code is a bitmask, 63 is all
 * six.  Blocks 2 and 3 need a socket: without a TCP stack they cannot run and
 * the program says so instead of reporting a failure.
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

#define F_REG   "PROGDIR:ft_reg"
#define F_TR    "PROGDIR:ft_tr"
#define F_GONE  "PROGDIR:ft_no_such_file"
#define D_777   "PROGDIR:ft_d777"
#define D_700   "PROGDIR:ft_d700"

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

static void sweep(void)
{
	remove(F_REG);
	remove(F_TR);
	remove(D_777);
	remove(D_700);
}

int main(void)
{
	struct stat st;
	int sock = -1;
	int fd, rc;
	mode_t oldmask;
	FILE *f;

	printf("fourtest - lseek/ftruncate guards, mkdir's umask, truncate's path\n\n");
	sweep();

	/* ---------------------------------------------------------------- 1 */
	printf("1. a socket descriptor, for blocks 2 and 3\n");
	{
		errno = 0;
		sock = socket(AF_INET, SOCK_STREAM, 0);
		printf("    socket() = %d, errno=%d\n", sock, errno);
		if (sock >= 0)
			pass(0, "got a socket descriptor");
		else
			printf("    no TCP stack: blocks 2 and 3 CANNOT RUN. Not a failure.\n");
	}

	/* ---------------------------------------------------------------- 2 */
	printf("2. lseek() on a socket  <-- used to Seek() the socket number\n");
	if (sock < 0) {
		printf("    SKIPPED, no socket\n");
	} else {
		errno = 0;
		rc = (int)lseek(sock, 0, SEEK_SET);
		printf("    lseek(sock,0,SEEK_SET) = %d, errno=%d (want %d ESPIPE)\n",
		       rc, errno, ESPIPE);
		if (rc != -1)
			fail("lseek", "it accepted a socket descriptor");
		else if (errno != ESPIPE)
			fail("lseek", "refused it, but not with ESPIPE");
		else
			pass(1, "lseek on a socket gives ESPIPE");
	}

	/* ---------------------------------------------------------------- 3 */
	printf("3. ftruncate() on a socket  <-- used to SetFileSize() it\n");
	if (sock < 0) {
		printf("    SKIPPED, no socket\n");
	} else {
		errno = 0;
		rc = ftruncate(sock, 0);
		printf("    ftruncate(sock,0) = %d, errno=%d (want %d EINVAL)\n",
		       rc, errno, EINVAL);
		if (rc != -1)
			fail("ftruncate", "it accepted a socket descriptor");
		else if (errno != EINVAL)
			fail("ftruncate", "refused it, but not with EINVAL");
		else
			pass(2, "ftruncate on a socket gives EINVAL");
	}

	/* ---------------------------------------------------------------- 4 */
	printf("4. lseek() and ftruncate() on a regular file (regression)\n");
	{
		int ok = 1;

		fd = open(F_REG, O_CREAT | O_TRUNC | O_RDWR, 0644);
		if (fd < 0) {
			fail("setup", "could not create the file");
			ok = 0;
		} else {
			if (write(fd, "0123456789", 10) != 10) {
				fail("setup", "short write"); ok = 0;
			}
			errno = 0;
			rc = (int)lseek(fd, 4, SEEK_SET);
			printf("    lseek(fd,4,SEEK_SET) = %d, errno=%d\n", rc, errno);
			if (rc != 4) { fail("lseek", "did not land at 4"); ok = 0; }

			errno = 0;
			rc = (int)lseek(fd, 0, SEEK_END);
			printf("    lseek(fd,0,SEEK_END) = %d, errno=%d\n", rc, errno);
			if (rc != 10) { fail("lseek", "end is not 10"); ok = 0; }

			errno = 0;
			rc = ftruncate(fd, 4);
			printf("    ftruncate(fd,4)      = %d, errno=%d\n", rc, errno);
			if (rc != 0) { fail("ftruncate", "failed on a regular file"); ok = 0; }
			close(fd);

			if (stat(F_REG, &st) != 0) { fail("stat", "failed"); ok = 0; }
			else {
				printf("    size after truncate  = %ld (want 4)\n", (long)st.st_size);
				if (st.st_size != 4) { fail("ftruncate", "wrong size"); ok = 0; }
			}
		}
		if (ok) pass(3, "both still work on a regular file");
	}

	/* ---------------------------------------------------------------- 5 */
	printf("5. mkdir() and the umask  <-- no existing block can see this\n");
	{
		int ok = 1;

		oldmask = umask(0022);
		printf("    umask set to 0022 (was 0%o)\n", (unsigned)oldmask);

		if (mkdir(D_777, 0777) != 0) {
			fail("mkdir", "could not create with 0777"); ok = 0;
		} else if (stat(D_777, &st) != 0) {
			fail("stat", "failed on the 0777 directory"); ok = 0;
		} else {
			printf("    mkdir(0777) -> stat 0%o (want 0755, was 0777)\n",
			       (unsigned)(st.st_mode & 0777));
			if ((st.st_mode & 0777) != 0755) {
				fail("mkdir", "the creation mask was not applied"); ok = 0;
			}
		}

		/* and the mask must not strip bits the caller did not ask for */
		if (mkdir(D_700, 0700) != 0) {
			fail("mkdir", "could not create with 0700"); ok = 0;
		} else if (stat(D_700, &st) != 0) {
			fail("stat", "failed on the 0700 directory"); ok = 0;
		} else {
			printf("    mkdir(0700) -> stat 0%o (want 0700)\n",
			       (unsigned)(st.st_mode & 0777));
			if ((st.st_mode & 0777) != 0700) {
				fail("mkdir", "0700 did not survive the mask"); ok = 0;
			}
		}

		umask(oldmask);
		if (ok) pass(4, "mkdir applies the umask, and only the umask");
	}

	/* ---------------------------------------------------------------- 6 */
	printf("6. truncate(): it works, and it sets errno when it fails\n");
	{
		int ok = 1;

		f = fopen(F_TR, "wb");
		if (!f) {
			fail("setup", "could not create the file"); ok = 0;
		} else {
			fputs("abcdefghij", f);
			fclose(f);
			errno = 0;
			rc = truncate(F_TR, 3);
			printf("    truncate(ft_tr,3) = %d, errno=%d\n", rc, errno);
			if (rc != 0) { fail("truncate", "failed on an existing file"); ok = 0; }
			else if (stat(F_TR, &st) != 0) { fail("stat", "failed"); ok = 0; }
			else {
				printf("    size = %ld (want 3)\n", (long)st.st_size);
				if (st.st_size != 3) { fail("truncate", "wrong size"); ok = 0; }
			}
		}

		/* it used to return -1 with errno untouched */
		remove(F_GONE);
		errno = 0;
		rc = truncate(F_GONE, 0);
		printf("    truncate(missing,0) = %d, errno=%d %s\n", rc, errno,
		       errno ? strerror(errno) : "NOT SET");
		if (rc != -1) { fail("truncate", "it claimed to truncate a missing file"); ok = 0; }
		else if (errno == 0) {
			fail("truncate", "returned -1 and left errno at 0"); ok = 0;
		}
		if (ok) pass(5, "truncate works and reports a real errno");
	}

	if (sock >= 0)
		close(sock);
	sweep();

	printf("\nblocks passed: ");
	for (rc = 0; rc < 6; rc++)
		printf("%d", (mask & (1 << rc)) ? 1 : 0);
	printf("   mask = %d of 63\n", mask);
	if (mask == 63)
		printf("ALL PASSED\n");
	else if (sock < 0 && mask == 57)
		printf("NO TCP STACK - blocks 2 and 3 could not run; the rest passed\n");
	else
		printf("SOME BLOCKS FAILED - read above\n");
	return mask;
}
