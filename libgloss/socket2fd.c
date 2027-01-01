/*
 * POSIX Compatibility Library for AmigaOS
 *
 * Written by Frank Wille <frank@phoenix.owl.de> in 2005
 *
 * $Id$
 *
 * Adapted for NewLib3 by Dennis van der Boon in 2018
 */


#include "bsdsocket.h"
#include <stdio.h>

FILE  *__sfp (struct _reent *);

int __socket2fd_r(struct _reent *ptr, int s)
{
  int fd;
  FILE * fp;
  if (s >= 0)
    {
    __fd_lock ();
    for (fd=0; fd<__maxfd; fd++)
      {
      if (fp = (FILE *) __fp[fd])
        {
        if (fp->_fdflags & FDFL_SOCKET)
          {
          if (s == fp->_handle)
            {
            __fd_unlock ();
            return fd;
            }
          }
        }
      }
    __fd_unlock ();
    if ((fp = __sfp (ptr)) == NULL)
      return -1;
    fp->_fdflags = FDFL_SOCKET | FDFL_INTERACTIVE;
    fp->_handle = s;
    if ((fd = __take_fd (fp, 0)) < 0)
      {
      release_raw_file (fp);
      return -1;
      }
    fp->_file = fd;
    return fd;
    }
  return -1;
}

int __socket2fd(int s)
{
  return __socket2fd_r (_REENT, s);
}
