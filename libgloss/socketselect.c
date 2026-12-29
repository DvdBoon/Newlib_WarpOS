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

int __socket_select(int nfds,fd_set *rd,fd_set *wr,fd_set *ex,
                    struct timeval *timeout,unsigned long *sigmask)
{
  int r;
  if (__init_bsdsocket(-1) >= 0)
    {
    r = WaitSelect(nfds,rd,wr,ex,timeout,sigmask);
    if (r == -1)
     errno = __socket_errno();
    return r;
    }
  /* WAS "return 5". It is UNREACHABLE and this change is tidying, not a bug
     fix -- I first wrote a comment here claiming it misreported five ready
     descriptors, and that was an overclaim. Why it cannot be reached:
     select.c is the only caller of __socket_select (nothing else in the tree
     references it); all five of its call sites -- :220, :264, :270, :279, :310
     -- sit inside "if (nsock)" or the nblock && nsock branch; nsock is only
     incremented at :135, :169 and :197 under "fp->_fdflags & FDFL_SOCKET", so
     it needs a live socket descriptor; and a socket descriptor needs
     __init_bsdsocket() to have succeeded, which caches SocketBase in a global
     (bsdsocket.c:29) that is cleared only at :56 -- before any socket exists --
     and closed only at program exit (:33-37). So by the time any caller reaches
     here, SocketBase is non-NULL and the branch above has already been taken.
     It is changed anyway because the value is wrong against this function's own
     contract, which select.c:221-227 and :308-315 spell out: < 0 is an error,
     > 0 is a count of ready descriptors and the fd_sets are then read back with
     amitcp2fd(). 5 is neither -- it would hand back three untouched fd_sets and
     add 5 to select()'s return -- and it is the only bare positive constant on a
     failure path in libgloss (isatty.c:111's 1 is a success return,
     pathconf.c:58's 107 is NAME_MAX). 0 is what the contract wants: no socket
     library means no sockets ready. -1 would be wrong -- it would fail a
     select() on plain files on a machine with no TCP stack. */
  return 0;
}
