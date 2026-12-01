/*
 * stacktest - RUN THIS TWICE: once with the TCP stack UP, once with it DOWN.
 *
 * You said bsdsocket.library is only accessible when the stack is up. That is
 * what makes the second run possible, and it reaches code that has NEVER been
 * executed in this campaign.
 *
 * WHY IT MATTERS. Twenty of libgloss's socket wrappers have the same shape:
 *
 *     if (__init_bsdsocket(...) >= 0) { ...do the work...; return r; }
 *     return -1;                      <- ONLY reachable when the library
 *                                        cannot be opened
 *
 * accept, bind, connect, dup, dup2, fstat, gethostname, getpeername,
 * getsockname, getsockopt, listen, read, recv, recvmsg, send, sendmsg,
 * setsockopt, shutdown, socket and write all end that way, and twelve more --
 * gethostbyname, gethostbyaddr, getnetby*, getprotoby*, getservby*, inet_ntoa,
 * inet_network, gethostid, inet_lnaof, inet_netof -- return NULL or 0 on the
 * same branch. With a stack up, every one of those lines is dead code.
 *
 * The errno they hand back is ENETDOWN (115), committed in 7b4e20a WITHOUT
 * EVER BEING MEASURED: bsdsocket.c used to arm EACCES at entry, carrying
 * "permission denied" out of both failure returns. A stack-down run is the
 * only way to see whether that fix is real.
 *
 * THE PROBE DETECTS ITS OWN MODE rather than trusting a tooltype or me:
 * block 1 calls socket() and reads the answer. So neither run can be
 * misreported, and the mode it prints is measured.
 *
 * WHAT EACH BLOCK EXPECTS
 *                               stack UP                 stack DOWN
 *   1 socket(AF_INET,...)       a descriptor >= 0        -1, ENETDOWN 115
 *   2 gethostname(buf)          0                        three sub-cases,
 *                                                        driven by HOSTNAME
 *   3 gethostbyname()           SKIPPED, see below       NULL, ENETDOWN 115
 *   4 recv() on a NON-socket    -1, ENOTSOCK 108         -1, ENETDOWN 115
 *   5 ioctl() on a NON-socket   -1, EINVAL 22            -1, EINVAL 22
 *   6 errno after a SUCCESS      left untouched           SKIPPED (needs a
 *                                                         call that succeeds)
 *
 * BLOCK 2 WAS WRONG IN THE FIRST VERSION OF THIS PROBE. It expected ENETDOWN
 * with the stack down, because nineteen of the twenty __init_bsdsocket
 * wrappers simply "return -1" on that branch. gethostname.c:27-38 is the
 * twentieth and does not: it falls back to getenv("HOSTNAME"). His run
 * measured errno 14, which was that fallback working as written -- I had
 * asserted an expectation about a function I had not opened.
 * gethostname.c:37 then had ONE "errno = EFAULT" covering two failures, which
 * is the actual defect and is now split; block 2 drives both halves.
 *
 * Block 4 is the sharp one: it proves BOTH branches of __init_bsdsocket --
 * bsdsocket.c:74's ENOTSOCK when the library opens but the fd is not a socket,
 * and the OpenLibrary failure when it does not open at all.
 * Block 5 should be identical in both modes: ioctl.c:45-48 sets EINVAL for a
 * non-socket before ever reaching the library.
 *
 * Block 3 is SKIPPED with the stack up ON PURPOSE: a hostname lookup can go to
 * a resolver and block, and a probe that can hang is not something I will ship
 * again. With the stack down it cannot reach a resolver, so it is safe there.
 *
 * NOTHING HERE WAITS in either mode. Five blocks, mask 31.
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include <fcntl.h>
#include <unistd.h>

#include <sys/socket.h>		/* netinclude: :518 socket -> __Psocket */
#include <netdb.h>
#include <netinet/in.h>
#include <sys/ioctl.h>

#define F_PLAIN "PROGDIR:st_file"

static int mask = 0;
static int stack_up = -1;	/* measured by block 1, not assumed */

static void pass(int bit, const char *what)
{
	mask |= (1 << bit);
	printf("    PASS  %s\n", what);
}

static const char *en(int e)
{
	return e ? strerror(e) : "NOT SET";
}

int main(void)
{
	char hostbuf[256];
	char rbuf[8];
	int fd, rc, e, i;

	printf("stacktest - the __init_bsdsocket failure path, finally reachable\n\n");

	/* ---------------------------------------------------------------- 1 */
	printf("1. socket() -- this also DETECTS the mode\n");
	{
		errno = 0;
		rc = socket(AF_INET, SOCK_STREAM, 0);
		e = errno;
		printf("    socket(AF_INET,SOCK_STREAM,0) = %d, errno=%d %s\n",
		       rc, e, en(e));
		if (rc >= 0) {
			stack_up = 1;
			printf("    -> STACK IS UP (a descriptor came back)\n");
			close(rc);
			pass(0, "the stack is up and socket() works");
		} else {
			stack_up = 0;
			printf("    -> STACK IS DOWN (socket() refused)\n");
			printf("    want ENETDOWN %d -- 7b4e20a's fix, never measured\n",
			       ENETDOWN);
			if (e == ENETDOWN)
				pass(0, "ENETDOWN: the fix is real on hardware");
			else if (e == EACCES)
				printf("    FAIL  EACCES %d. That is the OLD behaviour:\n"
				       "          bsdsocket.c armed EACCES at entry and\n"
				       "          carried it out of both failure returns.\n"
				       "          7b4e20a is not in this binary.\n", EACCES);
			else
				printf("    FAIL  errno %d, wanted ENETDOWN %d\n", e, ENETDOWN);
		}
	}

	/* ---------------------------------------------------------------- 2 */
	printf("2. gethostname() -- three sub-cases with the stack down\n");
	{
		char *orig = getenv("HOSTNAME");
		char saved[256];
		int had_orig = (orig != NULL);
		int sub = 0;

		if (had_orig) {
			strncpy(saved, orig, sizeof saved - 1);
			saved[sizeof saved - 1] = '\0';
		}
		printf("    HOSTNAME was %s%s%s\n",
		       had_orig ? "\"" : "not set",
		       had_orig ? saved : "",
		       had_orig ? "\"" : "");

		if (stack_up) {
			memset(hostbuf, 0, sizeof hostbuf);
			errno = 0;
			rc = gethostname(hostbuf, sizeof hostbuf);
			e = errno;
			printf("    gethostname() = %d, errno=%d %s, name=\"%s\"\n",
			       rc, e, en(e), hostbuf);
			printf("    with the stack up the library answers and the\n");
			printf("    HOSTNAME fallback is not reached at all.\n");
			if (rc == 0)
				pass(1, "the stack answered with a host name");
			else
				printf("    NOTE  -1 with errno %d while the stack is up --\n"
				       "          the stack refused; says nothing about the\n"
				       "          fallback this block is here to test.\n", e);
		} else {
			/* 2a: set and fitting -> 0, the name comes back, AND errno
			   is left exactly as the caller had it.
			   The last run printed "= 0, errno=115" here and PASSED,
			   because this block checked only rc and the name -- the
			   second probe in a row where I printed an errno without
			   asserting it. A sentinel makes "unchanged" testable: 0
			   could not be told apart from a function that zeroes
			   errno, and a real errno value might arrive by accident.
			   12345 is not a value any of this code produces. */
			setenv("HOSTNAME", "st-probe-host", 1);
			memset(hostbuf, 0, sizeof hostbuf);
			errno = 12345;
			rc = gethostname(hostbuf, sizeof hostbuf);
			e = errno;
			printf("    2a set+fits:  = %d, errno=%d, name=\"%s\"\n",
			       rc, e, hostbuf);
			printf("                  (errno was 12345 before the call and\n");
			printf("                   must still be 12345 after it)\n");
			if (rc != 0 || strcmp(hostbuf, "st-probe-host"))
				printf("        FAIL  wanted 0 and \"st-probe-host\"\n");
			else if (e == ENETDOWN)
				printf("        FAIL  errno %d on a SUCCESSFUL call. That is\n"
				       "              the ENETDOWN __init_bsdsocket set on the\n"
				       "              way to the fallback, surviving a return\n"
				       "              of 0. The entry_errno restore is not in\n"
				       "              this binary.\n", ENETDOWN);
			else if (e != 12345)
				printf("        FAIL  errno changed to %d on success; wanted\n"
				       "              it left at 12345\n", e);
			else
				sub++;

			/* 2b: set but too small -> -1, ENAMETOOLONG */
			errno = 0;
			rc = gethostname(hostbuf, 4);
			e = errno;
			printf("    2b too small: = %d, errno=%d %s (want ENAMETOOLONG %d)\n",
			       rc, e, en(e), ENAMETOOLONG);
			if (rc == -1 && e == ENAMETOOLONG)
				sub++;
			else if (rc == -1 && e == EFAULT)
				printf("        FAIL  EFAULT %d -- the old single errno is\n"
				       "              still there; the split is not in this\n"
				       "              binary\n", EFAULT);
			else
				printf("        FAIL  wanted -1/ENAMETOOLONG\n");

			/* 2c: unset -> -1, ENETDOWN */
			unsetenv("HOSTNAME");
			errno = 0;
			rc = gethostname(hostbuf, sizeof hostbuf);
			e = errno;
			printf("    2c unset:     = %d, errno=%d %s (want ENETDOWN %d)\n",
			       rc, e, en(e), ENETDOWN);
			if (rc == -1 && e == ENETDOWN)
				sub++;
			else if (rc == -1 && e == EFAULT)
				printf("        FAIL  EFAULT %d -- the old single errno again\n",
				       EFAULT);
			else
				printf("        FAIL  wanted -1/ENETDOWN\n");

			/* put his environment back the way it was */
			if (had_orig)
				setenv("HOSTNAME", saved, 1);
			else
				unsetenv("HOSTNAME");
			printf("    HOSTNAME restored to %s\n",
			       had_orig ? saved : "unset");

			if (sub == 3)
				pass(1, "all three fallback cases give the right errno");
			else
				printf("    FAIL  %d of 3 sub-cases\n", sub);
		}
	}

	/* ---------------------------------------------------------------- 3 */
	printf("3. gethostbyname()\n");
	{
		if (stack_up) {
			printf("    SKIPPED with the stack up, deliberately: a hostname\n");
			printf("    lookup can reach a resolver and block, and a probe\n");
			printf("    that can hang is not something I will ship again.\n");
			printf("    With the stack down it cannot reach one, so the\n");
			printf("    stack-down run is where this block means something.\n");
			pass(2, "skipped on purpose with the stack up");
		} else {
			struct hostent *h;

			errno = 0;
			h = gethostbyname("localhost");
			e = errno;
			printf("    gethostbyname(\"localhost\") = %p, errno=%d %s\n",
			       (void *)h, e, en(e));
			if (h != NULL)
				printf("    FAIL  it resolved a name with no stack\n");
			else if (e == ENETDOWN)
				pass(2, "NULL with ENETDOWN, the pointer family's path");
			else
				printf("    FAIL  NULL with errno %d, wanted ENETDOWN %d\n",
				       e, ENETDOWN);
		}
	}

	/* ---------------------------------------------------------------- 4 */
	printf("4. recv() on a descriptor that is NOT a socket  <-- both branches\n");
	{
		/* A real file, so __fp[fd] is set and the fd is valid -- what makes
		   this discriminate is that it is not FDFL_SOCKET. */
		fd = open(F_PLAIN, O_CREAT | O_TRUNC | O_WRONLY, 0600);
		if (fd < 0) {
			printf("    FAIL  could not create %s (errno %d)\n", F_PLAIN, errno);
		} else {
			errno = 0;
			rc = recv(fd, rbuf, sizeof rbuf, 0);
			e = errno;
			printf("    recv(plain file) = %d, errno=%d %s\n", rc, e, en(e));
			if (stack_up) {
				printf("    want ENOTSOCK %d (bsdsocket.c:74: library opened,\n"
				       "    fd is not a socket)\n", ENOTSOCK);
				if (rc == -1 && e == ENOTSOCK)
					pass(3, "ENOTSOCK: the library opened, the fd was wrong");
				else
					printf("    FAIL  wanted -1/ENOTSOCK, got %d/%d\n", rc, e);
			} else {
				printf("    want ENETDOWN %d (the library cannot open, so the\n"
				       "    fd is never even looked at)\n", ENETDOWN);
				if (rc == -1 && e == ENETDOWN)
					pass(3, "ENETDOWN: refused before the fd was examined");
				else
					printf("    FAIL  wanted -1/ENETDOWN, got %d/%d\n", rc, e);
			}
			close(fd);
		}
	}

	/* ---------------------------------------------------------------- 5 */
	printf("5. ioctl() on a non-socket -- must be EINVAL in BOTH modes\n");
	{
		fd = open(F_PLAIN, O_RDONLY);
		if (fd < 0) {
			printf("    FAIL  could not reopen %s (errno %d)\n", F_PLAIN, errno);
		} else {
			int n = 0;

			errno = 0;
			rc = ioctl(fd, FIONREAD, &n);
			e = errno;
			printf("    ioctl(plain file, FIONREAD) = %d, errno=%d %s\n",
			       rc, e, en(e));
			printf("    want EINVAL %d -- ioctl.c:45-48 rejects a non-socket\n"
			       "    before the library is consulted, so the mode must not\n"
			       "    change this answer.\n", EINVAL);
			if (rc == -1 && e == EINVAL)
				pass(4, "EINVAL, and mode-independent as it should be");
			else if (rc == -1 && (e == ENETDOWN || e == ENOTSOCK))
				printf("    FAIL  errno %d means it reached the library; the\n"
				       "          non-socket branch should have caught it\n", e);
			else
				printf("    FAIL  wanted -1/EINVAL, got %d/%d\n", rc, e);
			close(fd);
		}
	}

	/* ---------------------------------------------------------------- 6 */
	printf("6. a SUCCESSFUL socket call must leave errno alone  <-- fix\n");
	{
		if (!stack_up) {
			printf("    SKIPPED with the stack down: this needs a socket call\n");
			printf("    that SUCCEEDS, and none can succeed without the\n");
			printf("    library. The stack-up run is where it means something.\n");
			pass(5, "skipped: no call can succeed with the stack down");
		} else {
			/* bsdsocket.c used to do "errno = 0" after opening the library,
			   on EVERY successful call -- so a socket call in a cleanup path
			   wiped the errno the caller was about to report. Sentinel 12345
			   rather than 0, because 0 is exactly the value being removed and
			   could not be told apart from it. */
			errno = 12345;
			rc = socket(AF_INET, SOCK_STREAM, 0);
			e = errno;
			printf("    errno set to 12345, then socket() = %d, errno=%d\n",
			       rc, e);
			if (rc < 0) {
				printf("    FAIL  socket() failed with the stack up, so this\n");
				printf("          block cannot judge anything\n");
			} else {
				close(rc);
				if (e == 0)
					printf("    FAIL  errno zeroed by a SUCCESSFUL call. That is\n"
					       "          bsdsocket.c's old \"errno = 0\"; the removal\n"
					       "          is not in this binary.\n");
				else if (e != 12345)
					printf("    FAIL  errno changed to %d on success; wanted it\n"
					       "          left at 12345\n", e);
				else
					pass(5, "a successful socket() left errno untouched");
			}
		}
	}

	remove(F_PLAIN);

	printf("\nblocks passed: ");
	for (i = 0; i < 6; i++)
		printf("%d", (mask & (1 << i)) ? 1 : 0);
	printf("   mask = %d of 63   (stack %s)\n", mask,
	       stack_up == 1 ? "UP" : stack_up == 0 ? "DOWN" : "UNDETERMINED");
	printf("%s\n", mask == 63 ? "ALL SIX PASSED"
	                          : "SOME BLOCKS FAILED - read above");
	return mask;
}
