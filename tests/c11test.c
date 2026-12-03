/*
 * c11test.c -- does C11 <threads.h> work on WarpOS, over pthreads?
 *
 * Built and shaped after the existing pthtest.c, which passed 127/127: one
 * bit per check, printed as a mask so a partial pass is readable.
 *
 * The mapping under test (machine/_threads.h): thrd_t IS pthread_t, mtx_t
 * IS pthread_mutex_t, cnd_t IS pthread_cond_t, tss_t IS pthread_key_t,
 * once_flag IS pthread_once_t.  So bit 10 deliberately mixes the two
 * interfaces on one object -- if the typedefs were wrong, that is where it
 * shows.
 *
 * Return values are the C11 set, threads.h:42-48: thrd_success 4,
 * thrd_error 2, thrd_busy 1, thrd_nomem 3, thrd_timedout 5.  Every check
 * tests for thrd_success explicitly rather than for zero, because zero is
 * NOT success in C11.
 *
 *   bit 0  thrd_create / thrd_join round trip, the int result intact
 *   bit 1  thrd_exit's value arrives at thrd_join
 *   bit 2  mtx_init(plain) / lock / unlock / trylock / destroy
 *   bit 3  mtx_init(recursive) locks twice from one thread
 *   bit 4  mtx_timedlock times out, and returns thrd_timedout
 *   bit 5  cnd_wait blocks until another thread signals
 *   bit 6  cnd_timedwait times out, and returns thrd_timedout
 *   bit 7  tss_create / set / get / delete
 *   bit 8  call_once runs the function exactly once
 *   bit 9  thrd_current / thrd_equal / thrd_yield / thrd_sleep
 *   bit 10 a C11 mtx_t used through pthread_mutex_lock, and back
 *
 * Writes the report to PROGDIR:c11test.log, never RAM:.
 */

#include <threads.h>
#include <pthread.h>
#include <stdio.h>
#include <stdarg.h>
#include <string.h>
#include <errno.h>
#include <time.h>
#include <sys/time.h>

static FILE *log_fp;

static void
say (const char *fmt, ...)
{
  va_list ap;
  va_start (ap, fmt);
  vprintf (fmt, ap);
  va_end (ap);
  if (log_fp)
    {
      va_start (ap, fmt);
      vfprintf (log_fp, fmt, ap);
      va_end (ap);
    }
}

static unsigned mask = 0;
static void
pass (int bit, const char *what, int ok)
{
  if (ok)
    mask |= 1u << bit;
  say ("  bit %-2d %-46s %s\n", bit, what, ok ? "PASS" : "FAIL");
}

/* absolute deadline ms from now, for the timed calls */
static void
deadline (struct timespec *ts, long ms)
{
  struct timeval tv;
  gettimeofday (&tv, NULL);
  ts->tv_sec = tv.tv_sec + ms / 1000;
  ts->tv_nsec = (tv.tv_usec + (ms % 1000) * 1000L) * 1000L;
  if (ts->tv_nsec >= 1000000000L)
    {
      ts->tv_nsec -= 1000000000L;
      ts->tv_sec++;
    }
}

static long
ms_since (const struct timeval *a)
{
  struct timeval b;
  gettimeofday (&b, NULL);
  return (b.tv_sec - a->tv_sec) * 1000L + (b.tv_usec - a->tv_usec) / 1000L;
}

/* ---- bit 0 ---- */
static int
ret_body (void *a)
{
  return (int) (long) a + 1;
}

/* ---- bit 1 ---- */
static int exit_fellthrough = 0;
static int
exit_body (void *a)
{
  (void) a;
  thrd_exit (0x1234);
  exit_fellthrough = 1;
  return 0;
}

/* ---- bit 4: a thread that holds a mutex for a while ---- */
static mtx_t hold_mx;
static int
holder (void *a)
{
  struct timespec d;
  (void) a;
  mtx_lock (&hold_mx);
  d.tv_sec = 1; d.tv_nsec = 0;
  thrd_sleep (&d, NULL);
  mtx_unlock (&hold_mx);
  return 0;
}

/* ---- bit 5 ---- */
static mtx_t cmx;
static cnd_t cv;
static int signalled = 0;
static int
signaller (void *a)
{
  struct timespec d;
  (void) a;
  d.tv_sec = 0; d.tv_nsec = 300000000L;      /* 300 ms */
  thrd_sleep (&d, NULL);
  mtx_lock (&cmx);
  signalled = 1;
  cnd_signal (&cv);
  mtx_unlock (&cmx);
  return 0;
}

/* ---- bit 8 ---- */
static once_flag of = ONCE_FLAG_INIT;
static int once_count = 0;
static void
once_fn (void)
{
  once_count++;
}

int
main (void)
{
  thrd_t t, t2;
  int r, rc;
  long el = 0;
  struct timespec ts, dur;
  struct timeval t0;

  log_fp = fopen ("PROGDIR:c11test.log", "w");
  say ("=== c11test: C11 <threads.h> over pthreads on WarpOS ===\n\n");

  /* bit 0 */
  r = 0;
  rc = thrd_create (&t, ret_body, (void *) 100);
  pass (0, "thrd_create/thrd_join, result intact",
        rc == thrd_success && thrd_join (t, &r) == thrd_success && r == 101);
  say ("         (rc=%d joined r=%d)\n", rc, r);

  /* bit 1 */
  r = 0;
  rc = thrd_create (&t, exit_body, NULL);
  if (rc == thrd_success)
    thrd_join (t, &r);
  pass (1, "thrd_exit value reaches thrd_join",
        rc == thrd_success && r == 0x1234 && exit_fellthrough == 0);
  say ("         (r=0x%x fellthrough=%d)\n", r, exit_fellthrough);

  /* bit 2 */
  {
    mtx_t m;
    int ok = (mtx_init (&m, mtx_plain) == thrd_success);
    ok = ok && mtx_lock (&m) == thrd_success;
    ok = ok && mtx_unlock (&m) == thrd_success;
    ok = ok && mtx_trylock (&m) == thrd_success;
    ok = ok && mtx_unlock (&m) == thrd_success;
    mtx_destroy (&m);
    pass (2, "mtx plain: init/lock/unlock/trylock/destroy", ok);
  }

  /* bit 3 */
  {
    mtx_t m;
    int ok = (mtx_init (&m, mtx_recursive) == thrd_success);
    ok = ok && mtx_lock (&m) == thrd_success;
    ok = ok && mtx_lock (&m) == thrd_success;     /* twice, same thread */
    ok = ok && mtx_unlock (&m) == thrd_success;
    ok = ok && mtx_unlock (&m) == thrd_success;
    mtx_destroy (&m);
    pass (3, "mtx recursive: locks twice from one thread", ok);
  }

  /* bit 4 */
  {
    int ok;
    mtx_init (&hold_mx, mtx_timed);
    gettimeofday (&t0, NULL);
    if (thrd_create (&t2, holder, NULL) == thrd_success)
      {
        dur.tv_sec = 0; dur.tv_nsec = 100000000L;   /* let it take the lock */
        thrd_sleep (&dur, NULL);
        deadline (&ts, 300);
        rc = mtx_timedlock (&hold_mx, &ts);
        ok = (rc == thrd_timedout);
        el = ms_since (&t0);
        thrd_join (t2, NULL);
      }
    else
      { ok = 0; rc = -1; el = 0; }
    mtx_destroy (&hold_mx);
    /* pass() BEFORE say(), so the detail prints under its own verdict and
       not under the previous bit's.  */
    pass (4, "mtx_timedlock returns thrd_timedout", ok);
    say ("         (rc=%d after %ld ms, expect %d)\n", rc, el, thrd_timedout);
  }

  /* bit 5 */
  {
    int ok;
    mtx_init (&cmx, mtx_plain);
    cnd_init (&cv);
    gettimeofday (&t0, NULL);
    mtx_lock (&cmx);
    if (thrd_create (&t2, signaller, NULL) == thrd_success)
      {
        rc = cnd_wait (&cv, &cmx);
        el = ms_since (&t0);
        ok = (rc == thrd_success && signalled == 1 && el >= 200);
        mtx_unlock (&cmx);
        thrd_join (t2, NULL);
      }
    else
      { ok = 0; rc = -1; el = 0; mtx_unlock (&cmx); }
    pass (5, "cnd_wait blocks until signalled", ok);
    say ("         (rc=%d signalled=%d after %ld ms)\n", rc, signalled, el);
  }

  /* bit 6 */
  {
    int ok;
    gettimeofday (&t0, NULL);
    mtx_lock (&cmx);
    deadline (&ts, 300);
    rc = cnd_timedwait (&cv, &cmx, &ts);
    el = ms_since (&t0);
    ok = (rc == thrd_timedout && el >= 200);
    mtx_unlock (&cmx);
    pass (6, "cnd_timedwait returns thrd_timedout", ok);
    say ("         (rc=%d after %ld ms, expect %d)\n", rc, el, thrd_timedout);
    cnd_destroy (&cv);
    mtx_destroy (&cmx);
  }

  /* bit 7 */
  {
    tss_t k;
    int val = 77;
    int ok = (tss_create (&k, NULL) == thrd_success);
    ok = ok && tss_set (k, &val) == thrd_success;
    ok = ok && tss_get (k) == &val;
    tss_delete (k);
    pass (7, "tss_create/set/get/delete", ok);
  }

  /* bit 8 */
  call_once (&of, once_fn);
  call_once (&of, once_fn);
  call_once (&of, once_fn);
  pass (8, "call_once runs the function exactly once", once_count == 1);
  say ("         (once_count=%d)\n", once_count);

  /* bit 9 */
  {
    thrd_t me = thrd_current ();
    int ok = thrd_equal (me, thrd_current ()) != 0;
    thrd_yield ();
    dur.tv_sec = 0; dur.tv_nsec = 50000000L;    /* 50 ms */
    gettimeofday (&t0, NULL);
    ok = ok && thrd_sleep (&dur, NULL) == 0;    /* 0, NOT thrd_success */
    ok = ok && ms_since (&t0) >= 30;
    pass (9, "thrd_current/equal/yield/sleep", ok);
    say ("         (slept %ld ms)\n", ms_since (&t0));
  }

  /* bit 10 -- the typedefs really are the pthread types */
  {
    mtx_t m;
    int ok = (mtx_init (&m, mtx_plain) == thrd_success);
    ok = ok && pthread_mutex_lock (&m) == 0;      /* pthread call, C11 object */
    ok = ok && mtx_unlock (&m) == thrd_success;   /* and back again */
    mtx_destroy (&m);
    pass (10, "a C11 mtx_t locked by pthread_mutex_lock", ok);
  }

  say ("\n  mask = 0x%03x of 0x7ff   %s\n", mask,
       mask == 0x7ff ? "ALL PASS" : "SOMETHING FAILED");
  say ("=== done ===\n");
  if (log_fp)
    {
      fclose (log_fp);
      printf ("report also written to PROGDIR:c11test.log\n");
    }
  return mask == 0x7ff ? 0 : 1;
}
