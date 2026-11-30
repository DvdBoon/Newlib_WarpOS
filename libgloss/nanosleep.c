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
  int rc;
  int mydelay;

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

  mydelay = requested_time->tv_sec * USEC_PER_SEC;
  mydelay = mydelay + (requested_time->tv_nsec / NSEC_PER_USEC);
  rc = WaitTime(SIGBREAKF_CTRL_C, mydelay);

  if (rc != 0)
    {
    if (remaining_time != NULL)
      {
      unsigned long reqtotal, ftotal, stotal, elapsed, remain;

      GetSysTimePPC(&s);

      /* Done in total microseconds rather than per field.  The old form,
         "rs = reqtv.tv_sec - (s.tv_sec-f.tv_sec)" with a separate microsecond
         line, borrowed wrongly: tv_sec and tv_usec are UNSIGNED here
         (sys/_timeval.h maps them onto the AmigaOS tv_secs/tv_micro), so
         s.tv_usec < f.tv_usec wrapped, and "ru %= 1000000L" on a negative value
         stayed negative -- tv_nsec must not be.
         This shares mydelay's existing range limit: mydelay is an int, so a
         request above about 2147 seconds already cannot be expressed. */
      reqtotal = (unsigned long)reqtv.tv_sec * USEC_PER_SEC
               + (unsigned long)reqtv.tv_usec;
      ftotal   = (unsigned long)f.tv_sec * USEC_PER_SEC
               + (unsigned long)f.tv_usec;
      stotal   = (unsigned long)s.tv_sec * USEC_PER_SEC
               + (unsigned long)s.tv_usec;

      elapsed = (stotal >= ftotal) ? (stotal - ftotal) : 0;
      remain  = (reqtotal > elapsed) ? (reqtotal - elapsed) : 0;

      rs = (long)(remain / USEC_PER_SEC);
      ru = (long)(remain % USEC_PER_SEC);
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
