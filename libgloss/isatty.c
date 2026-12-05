/*
 * $Id$
 *
 * Adapted for NewLib3 by Dennis van der Boon in 2019
 */

#include "config.h"
#include "bsdsocket.h"
#include <_ansi.h>
#include <_syslist.h>
#include <stdlib.h>
#include <errno.h>
#include <stdio.h>

#pragma pack(push,2)
#include <proto/dos.h>
#pragma pack(pop)

extern int __maxfd;
extern int * __fp;

/* ENOTTY, not EINVAL, for "this is not a terminal" -- 5 Dec 2026.
 *
 * The three non-terminal branches below used to report EINVAL, and the
 * comment on the FDFL_DIRLOCK one said why: "EINVAL to match the two branches
 * around it; POSIX names ENOTTY for this case, but changing that convention
 * belongs in its own change, not in a crash fix."  This is that change.
 *
 * POSIX isatty(): it "shall return 0 and may set errno to [ENOTTY]" when the
 * descriptor is not associated with a terminal.  All three branches are
 * exactly that condition -- a socket, a directory Lock, and a handle
 * IsInteractive() says no to -- so all three now say ENOTTY.  getpass.c:87
 * already used it for the same condition, citing sys/errno.h:57.
 *
 * NOTHING IN THIS TREE READS isatty()'s ERRNO, checked before changing it:
 * the only caller is newlib/stdio/freopen.c:174, which tests the RETURN value
 * (`if (0 <= f && ! _isatty_r (ptr, f) ...`).  The other mentions are
 * comments -- fcntl.c:69 and socketselect.c:42.
 *
 * fcntl.c KEEPS its EINVAL deliberately.  Its case is F_SETFL with O_APPEND
 * on a socket or a directory (fcntl.c:65-76): an invalid ARGUMENT for that
 * descriptor, which is what POSIX gives EINVAL for.  Its reference to this
 * file is about the same class of missing FDFL_DIRLOCK guard, not a shared
 * errno value.
 *
 * MEASURED before the change, tests/einvalprobe2.c on hardware: isatty()
 * returned 0 with errno 22 for both an ordinary file and /dev/null, and 1
 * with errno 0 for fd 1 (the shell's output).  ENOTTY is 25 here.
 *
 * WHERE THAT ERRNO SURFACES, and it took the change itself to prove it.
 * fopen("/dev/null","a") used to return a handle and leave errno 22 while the
 * same open of an ordinary file left 0.  After this change the same probe
 * reports 25, so this function IS on fopen's path.  The whole chain, each
 * link read:
 *
 *   newlib/libc/stdio/fopen.c:157-158  __SAPP -> _fseek_r(.., SEEK_END),
 *                                      which needs a buffer, so __smakebuf
 *                                      runs; append modes only
 *   newlib/libc/stdio/fopen.c:167-169  setvbuf(.., 16384) for __SRD/__SRW
 *                                      only, with an explicit size --
 *                                      setvbuf.c:133 says it deliberately
 *                                      does NOT check isatty, which is why
 *                                      "r" and "w" stay at errno 0
 *   newlib/libc/stdio/makebuf.c:109    *couldbetty = S_ISCHR(st.st_mode)
 *   newlib/libc/stdio/makebuf.c:68     if (couldbetty && _isatty_r(..)) --
 *                                      isatty is asked ONLY about an fd that
 *                                      fstat called a character device
 *   libgloss/fstat.c:68-69             rewrites st_mode to S_IFCHR when a
 *                                      Seek leaves IoErr set, which is what
 *                                      makes /dev/null one: measured
 *                                      st_mode 020777, S_ISCHR=1, against a
 *                                      regular file's 0100644
 *   here                               IsInteractive() says no -> errno
 *
 * A WARNING ABOUT SEARCHING FOR THIS.  An earlier draft of this comment said
 * the chain was NOT established, because a grep for isatty across the
 * Newlib_WarpOS repository found only freopen.c:174 and fopen() does not use
 * freopen().  That grep was repo-wide, not TREE-wide: this repository tracks
 * only the newlib files the port changed, so newlib's own makebuf.c is not in
 * it.  The authoritative copy is the build tree,
 * /mnt/d/tmp/newlib-warpos-src/newlib-3.2.0/newlib/libc/stdio.  Search there
 * before concluding that nothing calls something.
 */

int _isatty (int fd)
{
  FILE * fp;
  if (fd >= __maxfd || fd < 0 || !(fp = (FILE *)__fp[fd]))
    {
    errno = EBADF;
    return 0;
    }
  if (fp->_fdflags & FDFL_SOCKET)
    {
    errno = ENOTTY;
    return 0;
    }
  /* open.c:180-181 stored a DIRECTORY's Lock() in _handle (fdflags.h:13), and
     IsInteractive() below takes a FileHandle.  A directory is not a terminal,
     so 0 is the answer. */
  if (fp->_fdflags & FDFL_DIRLOCK)
    {
    errno = ENOTTY;
    return 0;
    }
  if(!IsInteractive(fp->_handle))
    {
    errno = ENOTTY;
    return 0;
    }
  return 1;
}
