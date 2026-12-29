/*
 * POSIX Compatibility Library for AmigaOS
 *
 * Written by Frank Wille <frank@phoenix.owl.de> in 2005
 *
 * $Id$
 *
 * Adapted for NewLib3 by Dennis van der Boon in 2019
 */

#define __LINUX_ERRNO_EXTENSIONS__
#include "bsdsocket.h"

#pragma pack(push,2)
#include <exec/libraries.h>
#include <libraries/bsdsocket.h>
#include <workbench/startup.h>
#include <proto/exec.h>
#include <proto/dos.h>
#pragma pack(pop)

#include <stdio.h>
#include <string.h>
#include <stdlib.h>
#include <errno.h>

extern int * __fp;
extern int __maxfd;

struct Library *SocketBase = NULL;

const char *getprogname(void);

void _EXIT_4_bsdsocket(void)
{
  if (SocketBase)
    CloseLibrary(SocketBase);
}


/* bsdsocket.library has BSD error numbers, errno.h has newlib's.  Errno() and
   SO_ERROR both go through this table; a number that is not in it means the
   same in both, or is unknown, and stays as it is. */
int __socket_error(int error)
{
  static const unsigned char errors[] = {
    [11] = EDEADLK,
    [35] = EWOULDBLOCK, [36] = EINPROGRESS, [37] = EALREADY,
    [38] = ENOTSOCK, [39] = EDESTADDRREQ, [40] = EMSGSIZE,
    [41] = EPROTOTYPE, [42] = ENOPROTOOPT, [43] = EPROTONOSUPPORT,
    [44] = ESOCKTNOSUPPORT, [45] = EOPNOTSUPP, [46] = EPFNOSUPPORT,
    [47] = EAFNOSUPPORT, [48] = EADDRINUSE, [49] = EADDRNOTAVAIL,
    [50] = ENETDOWN, [51] = ENETUNREACH, [52] = ENETRESET,
    [53] = ECONNABORTED, [54] = ECONNRESET, [55] = ENOBUFS,
    [56] = EISCONN, [57] = ENOTCONN, [58] = ESHUTDOWN,
    [59] = ETOOMANYREFS, [60] = ETIMEDOUT, [61] = ECONNREFUSED,
    [62] = ELOOP, [63] = ENAMETOOLONG, [64] = EHOSTDOWN,
    [65] = EHOSTUNREACH, [66] = ENOTEMPTY, [67] = EPROCLIM,
    [68] = EUSERS, [69] = EDQUOT, [70] = ESTALE, [71] = EREMOTE,
    [77] = ENOLCK, [78] = ENOSYS, [79] = EFTYPE
  };

  if ((unsigned)error < sizeof(errors) && errors[error])
    return errors[error];
  return error;
}

int __socket_errno(void)
{
  return __socket_error(Errno());
}


int __init_bsdsocket(int s)
{
  FILE * fp;

  /* This function used to open by assigning EACCES to errno, carrying the
     author's own @@@ placeholder marker, and clear it again at the success
     point below -- so BOTH failure returns carried EACCES out: every socket
     call on a machine with no TCP stack reported "permission denied".
     ENETDOWN (115, "Network interface is not configured") is what actually
     happened, and it is now set on each failure path instead of armed up
     here.  The dead "static char prgname[256]" went with it: nothing ever
     read it, getprogname() being called directly below.  It cost NOTHING at
     runtime and this comment first claimed otherwise -- measured, .bss is 0
     bytes in the object both before and after, and the symbol is absent from
     the old object entirely, so gcc had already dropped the unused static at
     -O2.  Removing it is source tidying, not a saving. */
  if (!SocketBase) {
    struct TagItem tags[2];

    if (SocketBase = OpenLibrary("bsdsocket.library",4)) {
      /* No SBTC_ERRNOPTR: the library would write its own numbers in errno. */
      tags[0].ti_Tag = SBTM_SETVAL(SBTC_LOGTAGPTR);
      tags[0].ti_Data = (ULONG)getprogname();
      tags[1].ti_Tag = TAG_DONE;
      if (SocketBaseTagList(tags) != 0) {
        CloseLibrary(SocketBase);
        SocketBase = NULL;
        errno = ENETDOWN;
        return -1;
      }
    }
    else {
      errno = ENETDOWN;
      return -1;
    }
  }

  /* "errno = 0" used to be here, and it ran on EVERY successful call --
     including the s == -1 form that only opens the library, which is what the
     twenty socket wrappers use.  So every successful socket(), recv(), send()
     and so on cleared a caller's errno, and the cleanup idiom
         if (failed) { some_socket_call(); perror("..."); }
     printed "No error".
     Removing it breaks no caller: of the 40 callers of this function, none has
     an errno value live at the call -- the six that assign errno first (dup.c,
     dup2.c, fstat.c, ioctl.c, read.c, write.c) are guard clauses that set
     EBADF and return at once -- and none reads errno afterwards.  The one
     place that depends on errno across this call, gethostname.c's
     entry_errno, saves the value for itself.
     The failure paths are untouched: ENETDOWN at the two returns above and
     ENOTSOCK below are all set explicitly.
     POSIX permits a function to change errno on success, so this is a quality
     change and not a conformance fix.  A program testing "errno == 0" after a
     SUCCESSFUL socket call will see a difference; that program is misusing
     errno, which is only meaningful after a failure is indicated. */

  if (s != -1) {
    /* check if 's' is a socket and return AmiTCP socket-fd */
    if (s >= 0 && s < __maxfd && __fp[s]) {
      fp = (FILE *)__fp[s];
      if (fp->_fdflags & FDFL_SOCKET) {
        return fp->_handle;
      }
      else
        errno = ENOTSOCK;
    }
    else
      /* Out of range, negative, or no FILE in the slot: not a valid fd.  This
         arm used to assign nothing and fall into the "return -1" below, so
         every fd-form caller reported failure with errno untouched -- measured
         on hardware, 30 of 30 calls across the 15 fd-form wrappers left a
         sentinel value in place for both s = -5 and s = 9999.  POSIX requires
         EBADF for a bad descriptor; ENOTSOCK above covers only the in-range,
         not-a-socket case. */
      errno = EBADF;
    return -1;
  }

  return 0;
}
  static void *const __hunkctor_fini_EXIT_4_bsdsocket[2]
  __attribute__((section(".fini"), used)) = { (void *) _EXIT_4_bsdsocket, (void *) 120 };
