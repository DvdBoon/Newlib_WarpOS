/*
 * POSIX Compatibility Library for AmigaOS
 *
 * Written by Frank Wille <frank@phoenix.owl.de> in 2003
 *
 * $Id$
 *
 * Adapted for NewLib3 by Dennis van der Boon in 2018
 */


#include "bsdsocket.h"
#include <stdio.h>
#include <errno.h>

extern int * __fp;
extern int __maxfd;

int getfd (void);
FILE  *__sfp (struct _reent *);
int close(int file);

int dup2_r(struct _reent *ptr, int oldd, int newd)
{
  FILE *oldfp, *newfp;

  if (oldd >= __maxfd || oldd < 0 || !(oldfp = (FILE *)__fp[oldd]))
    {
    errno = EBADF;
    return -1;
    }

  if (newd >= __maxfd || newd < 0)
    {
    errno = EBADF;
    return -1;
    }

  if (oldd == newd)
    return newd;

  if (newfp = (FILE *)__fp[newd])
    {
    if (close(newd) < 0)
      return -1;
    /* oldd can be a copy of newd: then close() gave it another FILE.  */
    oldfp = (FILE *)__fp[oldd];
    }

  if (oldfp->_fdflags & FDFL_SOCKET) {
    if (__init_bsdsocket(-1) >= 0) {
      FILE * newfp;
      int dupsock;

      dupsock = Dup2Socket(oldfp->_handle, -1);
      if (dupsock >= 0) {
        if (newfp = __sfp (ptr)){          
          newfp->_file = newd;
          newfp->_fdflags = FDFL_SOCKET | FDFL_INTERACTIVE;
          newfp->_handle = dupsock;
          newfp->_fcntl = oldfp->_fcntl;
          __fp[newd] = (int)newfp;
          return newd;
        }
        /* Same inversion as dup.c:50 and the same fix: __sfp() failing is
           ENOMEM, not a socket error, and the duplicate still has to be
           closed. */
        CloseSocket(dupsock);
      }
      else
        /* Dup2Socket() itself failed -- Errno() belongs here, and nothing set
           it before. */
        errno = __socket_errno();
    }
    return -1;
  }

  else {
    __fp[newd] = (int)oldfp;
    oldfp->_nestcnt++;
  }
  return newd;
}

int dup2(int oldd, int newd)
{
  return dup2_r (_REENT, oldd, newd);
}
