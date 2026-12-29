

#include "bsdsocket.h"

int __Psocket(int domain,int type,int proto)
{
  int s,r;

  if (__init_bsdsocket(-1) >= 0)
    {
    s = socket(domain,type,proto);
    r = __socket2fd(s);

    if (r == -1)
      {
      /* __socket2fd() fails for two quite different reasons, and the old code
         could not tell them apart because it only looked at r.  If s is
         negative, socket() itself failed and Errno() is the right source.  If s
         is valid, socket() succeeded and the failure is local -- getfd()
         exhausted the descriptor table (errno ENOMEM, open.c:112) or __sfp()
         could not allocate a FILE (errno ENOMEM, newlib findfp.c).  In that
         case THE SOCKET WAS NEVER CLOSED and was lost for the life of the
         program, and errno = Errno() overwrote the accurate ENOMEM with the
         socket library's unrelated last error.
         dup.c:52 and dup2.c:59 already close a Dup2Socket() result when __sfp()
         fails; this is the same cleanup. */
      if (s >= 0)
        CloseSocket(s);
      else
        errno = __socket_errno();
      }

    return r;
    }
  return -1;
}
