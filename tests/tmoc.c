/* Measures __gthread_mutex_timedlock against real contention, in
   microseconds, using the same clock the deadline is built from.

   A holder task takes the mutex for 12 s.  Main then asks for it with a
   deadline 3 s out and reports how far past that deadline the call came
   back.  The loop now re-reads the deadline every pass instead of
   decrementing a budget, so the overshoot should be about one 1 ms slice
   plus whatever WaitTime() rounds up to.

   It first probes the clock, because an earlier run printed a microsecond
   field of exactly 840000, which suggests gettimeofday here may be coarser
   than a microsecond - and the measurement can only be as fine as the
   clock.  */

#include <stdio.h>
#include <time.h>
#include <sys/time.h>

typedef struct { char data[60]; } mtx_t;
typedef struct { int seconds; long nanoseconds; } gtime_t;

extern int __gthread_mutex_init (mtx_t *);
extern int __gthread_mutex_lock (mtx_t *);
extern int __gthread_mutex_unlock (mtx_t *);
extern int __gthread_mutex_timedlock (mtx_t *, const gtime_t *);
extern int __gthread_create (int *, void *(*) (void *), void *);
extern int __gthread_join (int, void **);

static mtx_t        m;
static volatile int holding = 0;

static long
usec_delta (const struct timeval *a, const struct timeval *b)
{
  return (long) (b->tv_sec - a->tv_sec) * 1000000L
         + (long) (b->tv_usec - a->tv_usec);
}

static void *
holder (void *unused)
{
  time_t t0;

  (void) unused;
  __gthread_mutex_lock (&m);
  holding = 1;

  t0 = time (NULL);
  while (time (NULL) - t0 < 12)
    ;

  __gthread_mutex_unlock (&m);
  holding = 0;
  return 0;
}

/* smallest non-zero step gettimeofday reports, in microseconds */
static long
probe_clock (void)
{
  long best = 0;
  int  i;

  for (i = 0; i < 3; i++)
    {
      struct timeval a, b;
      long d;

      gettimeofday (&a, 0);
      for (;;)
        {
          gettimeofday (&b, 0);
          d = usec_delta (&a, &b);
          if (d != 0)
            break;
        }
      if (best == 0 || d < best)
        best = d;
    }
  return best;
}

int
main (void)
{
  int            tid = 0;
  struct timeval before, after, now;
  gtime_t        deadline;
  time_t         s;
  int            rc;
  long           elapsed, overshoot;

  printf ("clock step: %ld us\n", probe_clock ());

  __gthread_mutex_init (&m);

  if (__gthread_create (&tid, holder, 0) != 0)
    {
      printf ("gthread_create FAILED\n");
      return 99;
    }

  s = time (NULL);
  while (!holding && time (NULL) - s < 5)
    ;
  printf ("holding=%d\n", holding);

  if (gettimeofday (&now, 0) != 0)
    {
      printf ("gettimeofday FAILED\n");
      return 98;
    }

  deadline.seconds     = (int) now.tv_sec + 3;
  deadline.nanoseconds = (long) now.tv_usec * 1000;

  gettimeofday (&before, 0);
  rc = __gthread_mutex_timedlock (&m, &deadline);
  gettimeofday (&after, 0);

  elapsed   = usec_delta (&before, &after);
  overshoot = elapsed - 3000000L;

  printf ("timedlock(now+3s): rc=%d\n", rc);
  printf ("elapsed=%ld us  overshoot=%ld us\n", elapsed, overshoot);

  if (rc == 0)
    __gthread_mutex_unlock (&m);

  __gthread_join (tid, 0);
  printf ("done\n");

  /* return the overshoot in milliseconds, capped, so it survives as an RC */
  if (overshoot < 0)
    overshoot = 0;
  overshoot /= 1000;
  if (overshoot > 250)
    overshoot = 250;
  return (int) overshoot;
}
