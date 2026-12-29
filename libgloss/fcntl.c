/*
 * POSIX Compatibility Library for AmigaOS
 *
 * Written by Frank Wille <frank@phoenix.owl.de> in 2003-2005
 *
 * $Id$
 *
 * Adapted for NewLib3 by Dennis van der Boon in 2019
 */


#include "bsdsocket.h"

#pragma pack(push,2)
#include <dos/dos.h>
#include <proto/dos.h>
#pragma pack(pop)

#include <stdarg.h>
#include <errno.h>
#include <fcntl.h>
#include <stdio.h>
#include <sys/ioctl.h>

extern int * __fp;
extern int __maxfd;

int getfd_from (int);

int fcntl(int fd, int cmd, ...)
{
  va_list vl;
  int newfd,flags,rc=0;
  FILE * fp;

  /* __fp holds __maxfd entries, so fd must be below it - the same guard
     read.c, write.c, lseek.c and the rest use. */
  if (fd >= __maxfd || fd < 0 || !(fp = (FILE *)__fp[fd]))
    {
    errno = EBADF;
    return -1;
    }

  va_start(vl,cmd);

  switch (cmd) {
    case F_DUPFD:
      newfd = va_arg(vl,int);
      if (newfd < 0 || newfd > 1023) {
        errno = EINVAL;
        rc = -1;
        break;
      }
      if ((newfd = getfd_from(newfd)) < 0) {
        rc = -1;
        break;
      }
      __fp[newfd] = (int)fp;
      fp->_nestcnt++;
      rc = newfd;
      break;

    case F_GETFD:
    case F_SETFD:
      break;            /* close-on-exec() not implemented */

    case F_GETFL:
      rc = fp->_fcntl & (O_ACCMODE | O_NONBLOCK | O_APPEND);
      if (fp->_fdflags & FDFL_SOCKET)
        rc = (rc & ~O_ACCMODE) | O_RDWR;
      break;

    case F_SETFL:
      flags = va_arg(vl,int) & (O_NONBLOCK | O_APPEND);
      if (flags & O_APPEND) {
        /* FDFL_DIRLOCK added 5 Dec 2026: open.c:180-181 puts a directory's
           Lock() in _handle (fdflags.h:13), and Seek() below would be handed
           it.  O_APPEND on a directory is as meaningless as on a socket, so
           the existing EINVAL is the right answer for both.  Same omission as
           fstat.c:75 and isatty.c:101 -- see tests/fourtest.c:1-9, where this
           class was enumerated for lseek.c and ftruncate.c but these four
           files were missed. */
        if (fp->_fdflags & (FDFL_SOCKET | FDFL_DIRLOCK)) {
          errno = EINVAL;
          rc = -1;
          break;
        }
        Seek(fp->_handle,0,OFFSET_END);
      }
      if (fp->_fdflags & FDFL_SOCKET) {
        /* The socket library has to know it: accept(), recv() and the
           others wait or return there. */
        LONG on = (flags & O_NONBLOCK) != 0;
        int s;

        if ((s = __init_bsdsocket(fd)) < 0) {
          rc = -1;
          break;
        }
        if (IoctlSocket(s,FIONBIO,(char *)&on) == -1) {
          errno = __socket_errno();
          rc = -1;
          break;
        }
      }
      fp->_fcntl = (fp->_fcntl & ~(O_NONBLOCK | O_APPEND)) | flags;
      break;

    default:
      errno = EINVAL;
      rc = -1;
      break;
  }

  va_end(vl);
  return rc;
}
