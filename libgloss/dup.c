/*
 * POSIX Compatibility Library for AmigaOS
 *
 * Written by Frank Wille <frank@phoenix.owl.de> in 2003-2005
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

int dup_r(struct _reent *ptr, int oldd)
{
  FILE * fp;
  int newd;

  if (oldd >= __maxfd || oldd < 0 || !(fp = (FILE *)__fp[oldd]))
    {
    errno = EBADF;
    return -1;
    }
  if ((newd = getfd()) < 0)
    return -1;

  if (fp->_fdflags & FDFL_SOCKET) {
    if (__init_bsdsocket(-1) >= 0) {
      FILE *newfp;
      int dupsock;

      dupsock = Dup2Socket(fp->_handle, -1);
      if (dupsock >= 0) {
        if (newfp = __sfp (ptr))   {
          newfp->_file = newd;
          newfp->_fdflags = FDFL_SOCKET | FDFL_INTERACTIVE;
          newfp->_handle = dupsock;
          newfp->_fcntl = fp->_fcntl;
          __fp[newd] = (int)newfp;
          return newd;
        }
        /* __sfp() failed, which is newlib out of FILE structures and sets
           ENOMEM.  This used to overwrite it with errno = Errno(), the socket
           library's unrelated last error -- the same inversion fixed in
           socket.c and accept.c (21ca34a).  The duplicate must still be
           closed or it is lost for the life of the program, and the missing
           braces made that line look like part of the else when it is reached
           only because the branch above returns. */
        CloseSocket(dupsock);
      }
      else
        /* Dup2Socket() ITSELF failed, and this is where Errno() belongs.  No
           errno was set here at all: control fell to the return below with
           whatever errno happened to hold. */
        errno = __socket_errno();
    }
    return -1;
  }

  else {
    __fp[newd] = (int)fp;
    fp->_nestcnt++;
  }
  return newd;
}

int dup(int oldd)
{
  return dup_r (_REENT, oldd);
}
