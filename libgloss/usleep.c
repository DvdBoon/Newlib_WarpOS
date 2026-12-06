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
#include <signal.h>		/* raise, SIGINT -- the Ctrl-C bridge below */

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
    /* THE Ctrl-C BRIDGE.  AmigaDOS `break` sets SIGBREAKF_CTRL_C; WaitTime
       reports it and myWaitPPC CLEARS it (functionsppc.c:1944), so without
       something here the break is simply swallowed and a C signal handler
       installed with signal() can never run.  Measured 6 Dec 2026: with
       SDL's own SIGINT handler installed (events/SDL_quit.c:68-78), a break
       set the bit on the PPC task and no SDL_QUIT event ever arrived.

       raise(SIGINT) is the bridge, and it reaches a handler because this
       newlib uses the SIMULATED signal arm -- verified from the archive, not
       assumed: libcwos.a's signal, raise, _raise_r, _signal_r, __sigtramp_r
       and _init_signal_r all come from lib_a-signal.o, `_dummy_raise` is
       present and `_dummy_simulated_signal` is absent, so SIGNAL_PROVIDED is
       undefined and signal.c:131-163 is live.  That _raise_r looks up
       ptr->_sig_func[sig], resets it to SIG_DFL and CALLS it.

       With NO handler registered it falls to _kill_r instead, which is
       libgloss's own kill.c:20-23: for SIGINT it does
       SignalPPC((struct TaskPPC *)pid, SIGBREAKF_CTRL_C) and returns 0.  That
       pid is the real task pointer -- getpid.c:19 is
       `return (int)FindTaskPPC(NULL)` -- so the effect is to put the bit back
       on ourselves, which is what we want anyway: the break is preserved for
       whatever polls next instead of being eaten here.

       SIGABRT was the WRONG signal to use for this, and an earlier version of
       this file raised it: kill.c handles only SIGTERM and SIGINT, so SIGABRT
       fell to kill.c:25 "errno = EINVAL; return -1" and the assignment below
       overwrote it -- dead code.  SIGINT is the one kill.c knows.

       The return is unchanged: -1 with EINTR, as POSIX asks and as select.c,
       sleep.c and nanosleep.c all do.  A handler that returns simply lets
       that happen. */
    raise(SIGINT);
    errno = EINTR;
    return -1;
    }
  return 0;
}
