/*
 * POSIX Compatibility Library for AmigaOS
 *
 * Written by Frank Wille <frank@phoenix.owl.de> in 2005
 *
 * $Id$
 *
 * Adapted for NewLib3 by Dennis van der Boon in 2018
 */

#include <fcntl.h>
#include <stdio.h>
#include "bsdsocket.h"

extern int * __fp;
int close(int);

int __Paccept(int fd, struct sockaddr *a, socklen_t *l)
{
  int s,r,newsock;

  if ((s = __init_bsdsocket(fd)) >= 0) {
    newsock = accept(s,a,(LONG *)l);
    r = __socket2fd(newsock);

    if (r == -1) {
      /* Same two cases as socket.c.  If newsock is negative, accept() failed
         and Errno() is the right source.  If it is valid, accept() succeeded
         and __socket2fd() failed locally -- getfd() out of descriptors (errno
         ENOMEM, open.c:112) or __sfp() out of FILEs (errno ENOMEM, newlib
         findfp.c) -- in which case THE ACCEPTED SOCKET WAS NEVER CLOSED, and
         errno = Errno() replaced the accurate ENOMEM with the socket library's
         unrelated last error.  A server looping on accept() under descriptor
         pressure leaked one socket per failed call.
         dup.c:52 and dup2.c:59 already do this cleanup for Dup2Socket(). */
      if (newsock >= 0)
        CloseSocket(newsock);
      else
        errno = __socket_errno();
    }
    else if (((FILE *)__fp[fd])->_fcntl & O_NONBLOCK)
      {
      /* The new socket has the non-blocking state of the listening one.  Not
         every TCP/IP stack does that by itself. */
      if (fcntl(r,F_SETFL,O_NONBLOCK) < 0)
        {
        int error = errno;

        close(r);
        errno = error;
        return -1;
        }
      }

    return r;
    }

  return -1;
}
