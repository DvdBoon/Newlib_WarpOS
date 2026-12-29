/*
 * POSIX Compatibility Library for AmigaOS
 *
 * Written by Frank Wille <frank@phoenix.owl.de> in 2005
 *
 * $Id$
 *
 * Adapted for NewLib3 by Dennis van der Boon in 2018
 */


#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include "bsdsocket.h"

int __Pgethostname(char *name, size_t len)
{
  int r;
  /* Captured BEFORE __init_bsdsocket() runs, because it overwrites errno --
     ENETDOWN when the library will not open.  Saving inside the else below
     would preserve that ENETDOWN instead of what the caller had. */
  int entry_errno = errno;

  if (__init_bsdsocket(-1) >= 0)
    {
    r = gethostname(name,len);
    if (r == -1)
     errno = __socket_errno();
    return r;
    }
  else {
    char *p;

    /* NO STACK.  This else is why gethostname() is the ONE of the twenty
       __init_bsdsocket wrappers that does not simply "return -1": it falls
       back to the HOSTNAME variable.  A probe of mine expected ENETDOWN here
       unconditionally and was wrong before it was written -- his stack-down
       run measured errno 14, which was this path working as written.

       What WAS wrong is the errno.  One "errno = EFAULT" covered two quite
       different failures, and EFAULT is "bad address", for an invalid
       pointer -- neither of them. */
    if (p = getenv("HOSTNAME"))
      {
      if (strlen(p)+1 <= len)
        {
        strcpy(name,p);

        /* THIS PATH SUCCEEDS, so errno must come out as the caller left it.
           Measured without this line: "= 0, errno=115" -- the ENETDOWN that
           __init_bsdsocket() set on its way to the fallback survived a
           SUCCESSFUL call.  select.c had the same shape with usleep(0)'s
           EINVAL, and close.c:66 with the __set_prot() it discards (20e42dd).
           NOT COVERED HERE, and wider: bsdsocket.c:75 sets "errno = 0" on
           every successful __init_bsdsocket(), so the stack-up path of this
           function and of the other nineteen wrappers zeroes a caller's errno
           on success.  Changing that touches all twenty and is left alone. */
        errno = entry_errno;
        return 0;
        }

      /* The variable exists but will not fit.  POSIX names ENAMETOOLONG for
         gethostname(), and truncating in silence would hide it. */
      errno = ENAMETOOLONG;
      return -1;
      }

    /* No stack and no HOSTNAME: there is no way to learn the name.
       __init_bsdsocket() has already set ENETDOWN for exactly this condition
       (bsdsocket.c:68 and :73) and the other nineteen wrappers hand that
       straight back.  It is set again here rather than inherited simply so
       this path states its own errno and does not depend on what a call
       between the two left behind.
       An earlier version of this comment claimed the reason was that getenv()
       might clobber it via GetVar -- THAT WAS A GUESS AND IT IS WRONG:
       getenv_r.c contains no reference to errno at all.  Inheriting would
       have worked; being explicit is a preference, not a necessity. */
    errno = ENETDOWN;
    }
  return -1;
}
