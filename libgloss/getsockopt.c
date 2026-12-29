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
#include <string.h>

int __Pgetsockopt(int fd, int lev, int nam, void *val, socklen_t *len)
{
  int s,r;
  if ((s = __init_bsdsocket(fd)) >= 0)
    {
    r = getsockopt(s,lev,nam,val,(LONG *)len);
    if (r == -1)
     errno = __socket_errno();
    else if (lev == SOL_SOCKET && nam == SO_ERROR && val && len && *len == sizeof(int))
      {
      int error;

      memcpy(&error,val,sizeof(error));
      error = __socket_error(error);
      memcpy(val,&error,sizeof(error));
      }
    return r;
    }
  return -1;
}
