/*
 * nanosleep implementation
 * (C)2006 Diego Casorran <diegocr()users.sf.net>
 * Brought to you under the BSD Licence.
 *
 * Adapted for NewLib3 by Dennis van der Boon in 2019
 */

#pragma pack(push,2)
#include <devices/timer.h>
#include <proto/dos.h>
#include <powerpc/powerpc_protos.h>
#pragma pack(pop)

#include <sys/time.h>
#include <stdlib.h>
#include <errno.h>
#include <signal.h>

#define NSEC_PER_USEC   1000            /* nanoseconds per microsecond */
#define USEC_PER_SEC    1000000         /* microseconds per second */
#define NSEC_PER_SEC    1000000000      /* nanoseconds per second */
#define MAX_CHUNK_SECS  1000            /* 1000 * USEC_PER_SEC fits a ULONG */

/* const on the first argument, to match the two declarations that exist:
   time.h:210 "int nanosleep (const struct timespec *rqtp, struct timespec *rmtp)"
   and machine/time.h:12, which says the same. The body only reads it.
   time.h's is behind "#if defined(_POSIX_TIMERS)" (:176-215), which a default
   compile does not define -- so a caller including <time.h> still gets an
   implicit declaration. That is a port-configuration question, not something
   this file can settle. */
int nanosleep(const struct timespec *requested_time, struct timespec *remaining_time)
{
  struct timeval reqtv;
  struct timeval f,s;
  long rs = 0, ru = 0 ;
  int rc = 0;
  ULONG sigs = 0;
  time_t secsleft;
  unsigned long usecpart;

  /* tv_nsec must be in [0, 1000000000).  The bound was "> NSEC_PER_SEC", which
     accepted exactly one second of nanoseconds, and nothing rejected a negative
     value. */
  if ((requested_time == NULL) || (requested_time->tv_sec < 0) ||
      (requested_time->tv_nsec < 0) || (requested_time->tv_nsec >= NSEC_PER_SEC))
    {
    errno = EINVAL;
    return -1;
    }

  /* reqtv WAS DECLARED AND NEVER ASSIGNED.  The remaining-time arithmetic below
     subtracts the elapsed time from it, so with a non-NULL remaining_time this
     function returned a remainder computed from an uninitialised struct. */
  reqtv.tv_sec  = requested_time->tv_sec;
  reqtv.tv_usec = requested_time->tv_nsec / NSEC_PER_USEC;

  if (remaining_time != NULL)
    GetSysTimePPC(&f);

  /* This was "mydelay = requested_time->tv_sec * USEC_PER_SEC" into an int, so
     a request above about 2147 seconds overflowed and the wait was wrong.  The
     wait is now split into whole-second chunks of at most MAX_CHUNK_SECS, each
     of which fits a ULONG as microseconds, followed by the sub-second part.  No
     product of the full request is ever formed.
     WaitTime()'s first argument is a SIGNAL MASK (powerpc.library LVO -552,
     powerpc/powerpc_protos.h:106); myWaitTime waits on "signals | SIGF_WAIT"
     (powerpclib/lib/functionsppc.c:2612), so a mask of 0 would make this
     uninterruptible.  usleep.c:33-40 is the pattern. */
  secsleft = requested_time->tv_sec;
  usecpart = (unsigned long)(requested_time->tv_nsec / NSEC_PER_USEC);

  while (secsleft > 0)
    {
    unsigned long chunk = (secsleft > MAX_CHUNK_SECS)
                        ? MAX_CHUNK_SECS : (unsigned long)secsleft;

    sigs = WaitTime(SIGBREAKF_CTRL_C, chunk * USEC_PER_SEC);
    if (sigs & SIGBREAKF_CTRL_C)
      break;
    secsleft -= chunk;
    }

  if (!(sigs & SIGBREAKF_CTRL_C) && usecpart)
    sigs = WaitTime(SIGBREAKF_CTRL_C, usecpart);

  if (sigs & SIGBREAKF_CTRL_C)
    {
    if (remaining_time != NULL)
      {
      unsigned long esec, eusec;

      GetSysTimePPC(&s);

      /* Elapsed as a (seconds, microseconds) pair, borrowing by hand.  No
         product is formed, so a request longer than 4294 seconds is still
         handled.  tv_sec and tv_usec are UNSIGNED here (sys/_timeval.h maps
         them onto the AmigaOS tv_secs/tv_micro), so a clock that appears to go
         backwards would wrap -- that case is taken as "nothing elapsed".
         The old code did "rs = reqtv.tv_sec - (s.tv_sec-f.tv_sec)" with a
         separate microsecond line and "ru %= 1000000L", which left tv_nsec
         negative whenever s.tv_usec < f.tv_usec. */
      if (s.tv_sec < f.tv_sec)
        {
        esec = 0;
        eusec = 0;
        }
      else if (s.tv_usec >= f.tv_usec)
        {
        esec  = (unsigned long)(s.tv_sec - f.tv_sec);
        eusec = (unsigned long)(s.tv_usec - f.tv_usec);
        }
      else if (s.tv_sec > f.tv_sec)
        {
        esec  = (unsigned long)(s.tv_sec - f.tv_sec) - 1UL;
        eusec = USEC_PER_SEC - (unsigned long)(f.tv_usec - s.tv_usec);
        }
      else
        {
        esec = 0;                       /* same second, clock went backwards */
        eusec = 0;
        }

      rs = (long)reqtv.tv_sec  - (long)esec;
      ru = (long)reqtv.tv_usec - (long)eusec;

      if (ru < 0)
        {
        ru += USEC_PER_SEC;
        rs--;
        }

      /* the wait can overrun the request; POSIX has no negative remainder */
      if (rs < 0)
        {
        rs = 0;
        ru = 0;
        }
      }

    errno = EINTR;
    rc = -1;
    }

  if (remaining_time != NULL)
    {
    remaining_time->tv_sec = rs;
    remaining_time->tv_nsec = (ru * NSEC_PER_USEC);
    }
  return(rc);
}
