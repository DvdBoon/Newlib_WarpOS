/*
 * $Id$
 *
 * Adapted for NewLib3 by Dennis van der Boon in 2019
 */

#pragma pack(push,2)
#include <dos/dos.h>
#include <powerpc/powerpc_protos.h>
#pragma pack(pop)

#include <sys/time.h>
#include <errno.h>

/*
 * sys/unistd.h:229 declares "unsigned sleep (unsigned int __seconds)", so a
 * caller including <unistd.h> reads r3 for a return value.  This was
 * "void sleep(int secs)", which never set it, and sleep.c includes no
 * <unistd.h> so the conflict was never in scope in this translation unit.
 * (netinclude/clib/netlib_protos.h:163 declares it void -- the two header
 * trees disagree; sys/unistd.h is the one a POSIX program gets.)
 *
 * WaitTime() is powerpc.library LVO -552 (powerpc/powerpc_protos.h:106) and its
 * FIRST ARGUMENT IS A SIGNAL MASK, not a seconds count.  myWaitTime
 * (powerpclib/lib/functionsppc.c:2612) waits on "signals | SIGF_WAIT", so a
 * mask of 0 leaves the deadline as the only wakeup and the delay cannot be
 * interrupted at all.  usleep.c:33-40 and nanosleep.c:43 are the pattern.
 *
 * The delay is in microseconds in a ULONG, so secs * 1000000 wraps above 4294 --
 * the old code made sleep(4295) wait about 33 ms.  Rather than clamp and
 * silently sleep less than asked, the wait is split into chunks of at most 1000
 * seconds (1000000000 microseconds), which honours the full duration.
 *
 * POSIX: return 0 when the whole interval elapsed, or the unslept remainder when
 * a signal cut it short.  GetSysTimePPC is LVO -684
 * (powerpc/powerpc_protos.h:56, takes a struct timeval *); nanosleep.c:39,49
 * brackets its wait the same way.
 */

unsigned sleep(unsigned int secs)
{
  struct timeval before, after;
  unsigned left = secs;

  while (left)
    {
    unsigned chunk = (left > 1000) ? 1000 : left;
    ULONG sigs;

    GetSysTimePPC(&before);

    sigs = WaitTime(SIGBREAKF_CTRL_C, chunk * 1000000);

    if (sigs & SIGBREAKF_CTRL_C)
      {
      unsigned elapsed;

      GetSysTimePPC(&after);

      /* tv_sec is unsigned here (sys/_timeval.h maps it onto the AmigaOS
         tv_secs), so a clock that appears to go backwards gives a huge
         difference -- the >= test below takes that to "nothing left". */
      elapsed = (unsigned)(after.tv_sec - before.tv_sec);

      errno = EINTR;
      return (elapsed >= left) ? 0 : left - elapsed;
      }

    left -= chunk;
    }

  return 0;
}
