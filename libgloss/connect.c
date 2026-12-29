/*
 * POSIX Compatibility Library for AmigaOS
 *
 * Written by Frank Wille <frank@phoenix.owl.de> in 2005
 *
 * $Id$
 *
 * Adapted for NewLib3 by Dennis van der Boon in 2018
 */


#include <errno.h>
#include "bsdsocket.h"


int __Pconnect(int fd, const struct sockaddr *a, socklen_t l)
{
  int s,r;

  if ((s = __init_bsdsocket(fd)) >= 0) {
    r = connect(s,a,l);
    if (r == -1)
     {
     errno = Errno();
     /* bsdsocket.library says 36, which is EIDRM in newlib's errno.h.
        Programs with a non-blocking socket wait for EINPROGRESS. */
     if (errno == 36)
       errno = EINPROGRESS;
     }
    return r;
    }

  return -1;
}
