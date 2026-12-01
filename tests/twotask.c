/* twotask - do two threads writing one FILE corrupt each other?
 *
 * This is the test N13 is about.  With _RETARGETABLE_LOCKING off,
 * sys/lock.h:9-25 makes every lock primitive ((void) 0), so _flockfile does
 * nothing and two threads sharing a FILE advance the same _p with no
 * interlock.
 *
 * Handshake: pthread_create / pthread_join, NOT a hand-rolled signal.  The
 * first version of this probe did a bare WaitPPC(SIGF_SINGLE) and hung with
 * the parent waiting forever.  pthread.c:1750-1752 waits as
 * "while (!inf->finished) Wait(SIGF_PARENT);" - a flag AND a loop, so a child
 * that finishes first does not strand the parent - and pthread.c:106-107 uses
 * SIGBREAKB_CTRL_F rather than the bit 4 I had picked by hand, which
 * exec/tasks.h:86 notes is "same as BLIT".  Under WARPUP libpthread still
 * creates the thread with CreateTaskPPC (pthread.c:1690-1700), so the test
 * exercises the same thing; and pthread.c has no _REENT/_impure_ptr handling
 * at all, so threads share the global reent.
 *
 * Each thread writes LINELEN identical characters then a newline - the parent
 * all 'A', the child all 'B'.  The parent then reads the file back and counts
 * lines that hold BOTH letters.
 *
 * Read the result the right way round: corruption PROVES the test has power.
 * Seeing none does NOT prove the library is safe - it may only mean the race
 * window was not hit on this run.
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <pthread.h>

#define LINELEN 60
#define ITERS   200
#define PATH    "PROGDIR:twotask.out"

static FILE *shared;

static void writer(char c)
{
  char buf[LINELEN + 1];
  int  i;

  for (i = 0; i < LINELEN; i++)
    buf[i] = c;
  buf[LINELEN] = '\0';

  for (i = 0; i < ITERS; i++)
    fprintf(shared, "%s\n", buf);
}

static void *child_body(void *arg)
{
  (void) arg;
  writer('B');
  return (void *) 1;
}

int main(void)
{
  pthread_t th;
  void     *ret = NULL;
  FILE     *rd;
  char      line[LINELEN + 8];
  int       lines = 0, mixed = 0, wrong = 0, a = 0, b = 0, rc;

  printf("twotask - two threads writing one FILE\n\n");

  if (!(shared = fopen(PATH, "w")))
    {
      printf("   STOP  cannot open %s\n", PATH);
      return 1;
    }
  printf("1. opened %s\n", PATH);

  printf("2. pthread_create\n");
  rc = pthread_create(&th, NULL, child_body, NULL);
  printf("   returned %d\n", rc);
  if (rc != 0)
    {
      printf("   STOP  pthread_create failed\n");
      fclose(shared);
      return 1;
    }

  printf("3. both threads writing %d lines of %d chars each\n", ITERS, LINELEN);
  writer('A');
  printf("   parent done, joining the child\n");
  rc = pthread_join(th, &ret);
  printf("   pthread_join returned %d, child returned %p\n", rc, ret);

  fclose(shared);

  printf("4. reading %s back\n", PATH);
  if (!(rd = fopen(PATH, "r")))
    {
      printf("   STOP  cannot reopen %s\n", PATH);
      return 1;
    }
  while (fgets(line, sizeof line, rd))
    {
      size_t n = strlen(line);
      int    i, hasA = 0, hasB = 0;

      while (n && (line[n-1] == '\n' || line[n-1] == '\r'))
        line[--n] = '\0';
      if (n == 0)
        continue;
      lines++;
      for (i = 0; i < (int)n; i++)
        {
          if (line[i] == 'A') hasA = 1;
          else if (line[i] == 'B') hasB = 1;
          else hasB = hasA = 1;          /* anything else counts as mixed */
        }
      if (hasA && hasB) mixed++;
      else if (hasA)    a++;
      else              b++;
      if (n != LINELEN) wrong++;
    }
  fclose(rd);

  printf("\n   lines read          : %d   (expected %d)\n", lines, ITERS * 2);
  printf("   all-A lines         : %d\n", a);
  printf("   all-B lines         : %d\n", b);
  printf("   MIXED lines         : %d\n", mixed);
  printf("   wrong-length lines  : %d\n", wrong);

  remove(PATH);

  if (mixed || wrong || lines != ITERS * 2)
    {
      printf("\nRESULT: CORRUPTION SEEN - the two threads interleave.\n");
      return 2;
    }
  printf("\nRESULT: no corruption on this run.  That is NOT proof of safety -\n");
  printf("        the race window may simply not have been hit.\n");
  return 0;
}
