/*
 * POSIX Compatibility Library for AmigaOS
 *
 * Written by Frank Wille <frank@phoenix.owl.de> in 2005
 *
 * $Id$
 *
 * Adapted for NewLib3 by Dennis van der Boon in 2019
 */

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
    struct TagItem tags[3];

    if (SocketBase = OpenLibrary("bsdsocket.library",4)) {
      tags[0].ti_Tag = SBTM_SETVAL(SBTC_ERRNOPTR(sizeof(errno)));
      tags[0].ti_Data = (ULONG)__errno();
      tags[1].ti_Tag = SBTM_SETVAL(SBTC_LOGTAGPTR);
      tags[1].ti_Data = (ULONG)getprogname();
      tags[2].ti_Tag = TAG_DONE;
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

  errno = 0;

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
    return -1;
  }

  return 0;
}
  static void *const __hunkctor_fini_EXIT_4_bsdsocket[2]
  __attribute__((section(".fini"), used)) = { (void *) _EXIT_4_bsdsocket, (void *) 120 };
