/*
 * $Id$
 *
 * Adapted for NewLib3 by Dennis van der Boon in 2019
 */

#pragma pack(push,2)
#include <dos/dos.h>
#include <powerpc/powerpc_protos.h>
#pragma pack(pop)

#include <errno.h>

void sleep(int secs)
{
  if (secs>0)
    {
    /* WaitTime()'s FIRST ARGUMENT IS A SIGNAL MASK -- powerpc.library LVO -552,
       powerpc/powerpc_protos.h:106 -- not a seconds count.  Passing 0 waited on
       no signal at all, so Ctrl-C could not break a sleep().  usleep.c:33-40
       and nanosleep.c:43 are the pattern.
       The delay wrapped as well: secs is an int, so secs * 1000000 overflows
       above 2147, and above 4294 the unsigned result wraps -- sleep(4295) waited
       about 33 ms.  Clamped the same way select.c does. */
    ULONG sigs = WaitTime(SIGBREAKF_CTRL_C,
                          (secs > 1000) ? 1000000000
                                        : (ULONG)secs * 1000000);

    if (sigs & SIGBREAKF_CTRL_C)
      errno = EINTR;
    }
}
