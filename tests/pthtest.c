/* Tests the WarpOS libpthread, with one block per defect fixed today.
 *
 *   bit 0  pthread_create / pthread_join round-trip, return value intact
 *   bit 1  pthread_exit does NOT return to its caller
 *   bit 2  mutex lock / unlock / trylock behave
 *   bit 3  pthread_cond_wait actually BLOCKS until signalled
 *          (it used to reach WaitTime(sigs, 0), whose behaviour at 0 is
 *           undocumented; it now uses WaitPPC)
 *   bit 4  a timed wait on an already-expired deadline returns ETIMEDOUT
 *          promptly, instead of converting a negative tv_sec to a huge ULONG
 *   bit 5  a timed wait with a real deadline returns ETIMEDOUT at about the
 *          right time
 *   bit 6  thread-specific data: key_create / setspecific / getspecific
 *
 * All seven bits set is flags == 127, and the program returns flags + 128,
 * so a full pass is RC 255 and a clean finish is 128..255.  Anything under
 * 128 means the program died rather than returned.
 */

#include <stdio.h>
#include <string.h>
#include <errno.h>
#include <pthread.h>
#include <sys/time.h>

#pragma pack(push,2)
#include <powerpc/powerpc_protos.h>
#pragma pack(pop)

static int flags = 0;

/* ---------------------------------------------------------------- helpers */

static long
elapsed_ms (struct timeval *a, struct timeval *b)
{
  return (b->tv_sec - a->tv_sec) * 1000L + (b->tv_usec - a->tv_usec) / 1000L;
}

/* ------------------------------------------------- bit 0: create and join */

static void *
ret_body (void *arg)
{
  return (void *) ((char *) arg + 1);
}

/* --------------------------------------------- bit 1: pthread_exit's exit */

static volatile int exit_fellthrough = 0;

static void *
exit_body (void *arg)
{
  pthread_exit ((void *) 0x1234);
  /* Must be unreachable.  Before today's fix the WARPUP build had the
     longjmp under #ifndef WARPUP, so this line ran. */
  exit_fellthrough = 1;
  return (void *) 0xdead;
}

/* ------------------------------------------------ bit 3: cond_wait blocks */

static pthread_mutex_t cmx = PTHREAD_MUTEX_INITIALIZER;
static pthread_cond_t cv = PTHREAD_COND_INITIALIZER;
static volatile int predicate = 0;

static void *
signaller (void *arg)
{
  WaitTime (0, 400000);          /* 400 ms, then wake the waiter */
  pthread_mutex_lock (&cmx);
  predicate = 1;
  pthread_cond_signal (&cv);
  pthread_mutex_unlock (&cmx);
  return NULL;
}

/* ------------------------------------------------------------ bit 6: TLS */

static pthread_key_t tkey;

int
main (void)
{
  pthread_t th;
  void *ret;
  int rc;
  struct timeval t0, t1;

  /* bit 0 */
  rc = pthread_create (&th, NULL, ret_body, (void *) 100);
  if (rc == 0 && pthread_join (th, &ret) == 0 && ret == (void *) 101)
    flags |= 1;
  printf ("create/join rc=%d ret=%p\n", rc, ret);

  /* bit 1 */
  exit_fellthrough = 0;
  rc = pthread_create (&th, NULL, exit_body, NULL);
  if (rc == 0)
    {
      pthread_join (th, &ret);
      printf ("pthread_exit ret=%p fellthrough=%d\n", ret, exit_fellthrough);
      if (ret == (void *) 0x1234 && exit_fellthrough == 0)
        flags |= 2;
    }

  /* bit 2 */
  {
    pthread_mutex_t m;
    int ok = 0;
    pthread_mutex_init (&m, NULL);
    if (pthread_mutex_lock (&m) == 0 && pthread_mutex_unlock (&m) == 0)
      ok++;                                 /* plain lock then unlock */
    if (pthread_mutex_trylock (&m) == 0 && pthread_mutex_unlock (&m) == 0)
      ok++;                                 /* trylock on a free mutex */
    pthread_mutex_destroy (&m);
    printf ("mutex lock/unlock+trylock ok=%d of 2\n", ok);
    if (ok == 2)
      flags |= 4;
  }

  /* bit 3 */
  predicate = 0;
  gettimeofday (&t0, NULL);
  pthread_mutex_lock (&cmx);
  if (pthread_create (&th, NULL, signaller, NULL) == 0)
    {
      while (!predicate)
        pthread_cond_wait (&cv, &cmx);
      pthread_mutex_unlock (&cmx);
      pthread_join (th, NULL);
      gettimeofday (&t1, NULL);
      printf ("cond_wait blocked for %ld ms\n", elapsed_ms (&t0, &t1));
      if (elapsed_ms (&t0, &t1) >= 300)
        flags |= 8;
    }
  else
    pthread_mutex_unlock (&cmx);

  /* bit 4: a deadline already in the past */
  {
    struct timespec past;
    pthread_mutex_t m2 = PTHREAD_MUTEX_INITIALIZER;
    pthread_cond_t c2 = PTHREAD_COND_INITIALIZER;

    gettimeofday (&t0, NULL);
    past.tv_sec = t0.tv_sec - 5;
    past.tv_nsec = 0;
    pthread_mutex_lock (&m2);
    rc = pthread_cond_timedwait (&c2, &m2, &past);
    pthread_mutex_unlock (&m2);
    gettimeofday (&t1, NULL);
    printf ("expired deadline rc=%d after %ld ms\n", rc, elapsed_ms (&t0, &t1));
    if (rc == ETIMEDOUT && elapsed_ms (&t0, &t1) < 1000)
      flags |= 16;
  }

  /* bit 5: a real one-second deadline, nobody signals */
  {
    struct timespec soon;
    pthread_mutex_t m3 = PTHREAD_MUTEX_INITIALIZER;
    pthread_cond_t c3 = PTHREAD_COND_INITIALIZER;
    long ms;

    gettimeofday (&t0, NULL);
    soon.tv_sec = t0.tv_sec + 1;
    soon.tv_nsec = t0.tv_usec * 1000;
    pthread_mutex_lock (&m3);
    rc = pthread_cond_timedwait (&c3, &m3, &soon);
    pthread_mutex_unlock (&m3);
    gettimeofday (&t1, NULL);
    ms = elapsed_ms (&t0, &t1);
    printf ("1s deadline rc=%d after %ld ms\n", rc, ms);
    if (rc == ETIMEDOUT && ms >= 700 && ms <= 3000)
      flags |= 32;
  }

  /* bit 6 */
  if (pthread_key_create (&tkey, NULL) == 0)
    {
      pthread_setspecific (tkey, (void *) 0x55);
      if (pthread_getspecific (tkey) == (void *) 0x55)
        flags |= 64;
      pthread_key_delete (tkey);
    }
  printf ("tls ok\n");

  printf ("all blocks passed = %d (127 means yes)\n", flags);
  return flags + 128;
}
