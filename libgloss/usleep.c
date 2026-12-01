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

/**
 * This isn't a 100% implementation since alarm()/SIGALARM isnt supported
 * (yet!) on this current stdlib for amigift ...
 *
 * man:
 * http://www.opengroup.org/onlinepubs/007908799/xsh/usleep.html
 */

int usleep(unsigned long usec)
{
  int result;

  /* The spec cited above: "The useconds argument must be less than
     1,000,000.  If the value of useconds is 0, then the call has no effect."
     So >= 1000000 is EINVAL, which this already had right -- but ZERO IS A
     SUCCESSFUL NO-OP, not an error.  It used to return -1/EINVAL, and
     select.c called usleep(timeout->tv_usec) unguarded, so a select() with
     tv_usec == 0 returned 0 for its timeout while leaving errno at EINVAL.
     select.c:350 now guards that call as well, but the defect was here. */
  if (usec >= 1000000)
    {
    errno = EINVAL;
    return -1;
    }

  /* Returning rather than calling WaitTime(mask, 0): select.c:32-33 records
     that timer.device may have trouble with a zero delay, and "no effect" is
     exactly what the spec asks for. */
  if (usec == 0)
    return 0;

  result = WaitTime(SIGBREAKF_CTRL_C, usec );

  if (result & SIGBREAKF_CTRL_C )
    {
    /* This used to call raise(SIGABRT) first, which was DEAD CODE: raise()
       lives in libcwos.a, _raise_r sends a SIG_DFL signal to _kill_r, and kill
       is libgloss's own -- kill.c:20 handles ONLY SIGTERM and SIGINT, so
       anything else falls to kill.c:25 "errno = EINVAL; return -1", which the
       line below then overwrote.  Harmless as it stood, but a trap: the moment
       kill.c learns SIGABRT, a Ctrl-C inside usleep would start killing
       programs.  -1 with EINTR is what POSIX asks for and what select.c,
       sleep.c and nanosleep.c all do. */
    errno = EINTR;
    return -1;
    }
  return 0;
}
