/*
 * $Id$
 *
 * sigprocmask() for WarpOS, written 1 Dec 2026.
 */

#include "config.h"
#include <_ansi.h>
#include <_syslist.h>
#include <errno.h>
#include <signal.h>

/* WHY THIS EXISTS.  An undefined-symbol sweep over the 34 installed archives
   found sigprocmask referenced by libcwos.a(lib_a-hash_page.o) and defined by
   nothing under /gg, so the whole ndbm / hash database could not be linked.
   Measured: linking with -u __get_page failed with "undefined reference to
   sigprocmask".  There is exactly one call site, hash_page.c:867-876:

       (void)sigfillset(&set);
       (void)sigprocmask(SIG_BLOCK, &set, &oset);
       if ((hashp->fp = mkstemp(namestr)) != -1) { (void)unlink(namestr); ... }
       (void)sigprocmask(SIG_SETMASK, &oset, (sigset_t *)NULL);

   It blocks everything across mkstemp+unlink so the temporary file cannot be
   left behind, and discards both results.

   sigfillset and its siblings are MACROS (sys/signal.h:197-201) --
   sigfillset(what) is (*(what) = ~(0), 0) -- which is why they needed nothing
   and this function is the only real one in that passage.

   WHY IT CORRECTLY DOES NOTHING TO THE MACHINE.  Nothing on this system
   delivers a signal asynchronously.  libcwos.a(lib_a-signal.o) holds newlib's
   own handler table, and signal.c:132-149 shows _raise_r looking the handler
   up and calling _kill_r when it is SIG_DFL -- i.e. raise() runs the handler
   on the caller's own stack, synchronously.  libgloss's kill.c turns SIGTERM
   and SIGINT into SignalPPC(task, SIGBREAKF_CTRL_C), which sets a bit the task
   must poll through Wait/SetSignal; it does not interrupt code to run
   anything.  So no handler can execute between mkstemp and unlink, and the
   window hash_page.c guards against does not exist here.

   This function therefore keeps the mask as bookkeeping and makes no OS call
   at all -- note the absence of any Amiga header above.  A caller that
   round-trips a mask gets consistent values back; nothing claims delivery was
   suppressed, because nothing is delivered.

   MEASURED VALUES for this target, from the preprocessor rather than from
   reading sys/signal.h, which carries five alternative blocks with
   conflicting numbers (SIGKILL is 2 in one of them and 9 in another):
   __POSIX_VISIBLE 200809, NSIG 32, SIG_SETMASK 0, SIG_BLOCK 1, SIG_UNBLOCK 2,
   SIGINT 2, SIGABRT 6, SIGKILL 9, SIGTERM 15, SIGSTOP 17.  sigset_t is
   unsigned long (sys/_sigset.h:41) and the set macros shift by the signal
   number, so 32 signals fit exactly.

   WHAT IS STILL NOT PROVIDED, so nobody looks for it here: sigaction,
   sigpending, sigsuspend, sigwait, killpg and sigpause are all declared in
   sys/signal.h and defined nowhere under /gg.  Only sigprocmask was blocking a
   shipped member.  */

/* Process-wide, not per-task.  The mask has no effect on behaviour, so one
   word is enough and there is nothing for a second task to race over that
   would change what the machine does.

   NO SIGKILL/SIGSTOP SPECIAL CASE, and that is deliberate.  I wrote one first,
   on the strength of the Unix rule.  What POSIX actually says
   (pthread_sigmask(3p) DESCRIPTION, which sigprocmask(3p) refers to for all
   its text) is "It is not possible to block those signals which cannot be
   ignored", enforced "without causing an error to be indicated" -- and it
   never names SIGKILL or SIGSTOP.  On this target that set is EMPTY: newlib's
   signal.c has no special case for any signal number, so _signal_r accepts
   SIG_IGN for every one of them.  Dropping those two bits would therefore be
   a Unix rule this port does not implement, and it would make SIG_SETMASK(x)
   followed by a query return something other than x.  */
static sigset_t __sigblocked = 0;

int sigprocmask (int how, const sigset_t *set, sigset_t *oset)
{
  sigset_t old = __sigblocked;

  /* pthread_sigmask(3p) DESCRIPTION, quoted: "If set is a null pointer, the
     value of the argument how is not significant", and "the thread's signal
     mask shall be unchanged".  So a nonsense how on a query must NOT be
     reported as an error, and how is validated only when set is given.  */
  if (set != NULL)
    {
      switch (how)
	{
	case SIG_BLOCK:
	  __sigblocked |= *set;
	  break;
	case SIG_UNBLOCK:
	  __sigblocked &= ~*set;
	  break;
	case SIG_SETMASK:
	  __sigblocked = *set;
	  break;
	default:
	  /* pthread_sigmask(3p) ERRORS: the function "shall fail" with EINVAL
	     when "The value of the how argument is not equal to one of the
	     defined values."  Mandatory, not a "may fail", and it is the only
	     error the page lists.  The mask is unchanged here: old was only
	     read.  */
	  errno = EINVAL;
	  return -1;
	}
    }

  /* Written from the value captured before the change, so oset == set works,
     and after the switch so a failing call writes nothing.  That last part is
     a CHOICE, not conformance: pthread_sigmask(3p) says what happens to the
     thread's mask on failure but says nothing about oset, so its contents
     after a failed call are unspecified there.  Leaving it untouched is the
     behaviour a caller can actually rely on.  */
  if (oset != NULL)
    *oset = old;

  return 0;
}
