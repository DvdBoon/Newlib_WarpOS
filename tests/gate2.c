/* Gate 2: does ObtainSemaphorePPC nest for a single task?
 *
 * findfp.c:363-364 use __LOCK_INIT_RECURSIVE, so __retarget_lock_acquire_
 * recursive has to be re-entrant for one task.  exec/semaphores.h:40-47 shows
 * struct SignalSemaphore carrying ss_NestCount and ss_Owner, and
 * semaphoresPPC.h:10-14 embeds it as ssppc_SS - but whether the PPC Obtain at
 * library offset -378 honours it is not documented anywhere I could find.
 *
 * Step 3 is the whole test: a second Obtain from the same task either returns
 * or hangs.  ss_NestCount is printed at each step so the count is visible
 * rather than inferred.
 */

#include <stdio.h>

#pragma pack(push,2)
#include <powerpc/powerpc_protos.h>
#include <powerpc/semaphoresPPC.h>
#pragma pack(pop)

static struct SignalSemaphorePPC sem;

int main(void)
{
  LONG rc;

  printf("gate2 - does ObtainSemaphorePPC nest for one task?\n\n");

  rc = InitSemaphorePPC(&sem);
  printf("1. InitSemaphorePPC returned %ld (SSPPC_SUCCESS is %ld)\n",
         (long)rc, (long)SSPPC_SUCCESS);
  if (rc != SSPPC_SUCCESS)
    {
      printf("   STOP  could not create the semaphore\n");
      return 1;
    }
  printf("   ss_NestCount = %d\n", (int)sem.ssppc_SS.ss_NestCount);

  printf("2. first Obtain\n");
  ObtainSemaphorePPC(&sem);
  printf("   held, ss_NestCount = %d\n", (int)sem.ssppc_SS.ss_NestCount);

  printf("3. second Obtain from the SAME task - if it does not nest, it hangs here\n");
  ObtainSemaphorePPC(&sem);
  printf("   held twice, ss_NestCount = %d\n", (int)sem.ssppc_SS.ss_NestCount);

  printf("4. AttemptSemaphorePPC while this task already holds it\n");
  rc = AttemptSemaphorePPC(&sem);
  printf("   returned %ld (ATTEMPT_SUCCESS is %ld), ss_NestCount = %d\n",
         (long)rc, (long)ATTEMPT_SUCCESS, (int)sem.ssppc_SS.ss_NestCount);
  if (rc == ATTEMPT_SUCCESS)
    {
      ReleaseSemaphorePPC(&sem);
      printf("   released the Attempt, ss_NestCount = %d\n",
             (int)sem.ssppc_SS.ss_NestCount);
    }

  printf("5. releasing the two Obtains\n");
  ReleaseSemaphorePPC(&sem);
  printf("   after one release,  ss_NestCount = %d\n", (int)sem.ssppc_SS.ss_NestCount);
  ReleaseSemaphorePPC(&sem);
  printf("   after two releases, ss_NestCount = %d\n", (int)sem.ssppc_SS.ss_NestCount);

  FreeSemaphorePPC(&sem);

  printf("\nRESULT: ObtainSemaphorePPC NESTS for a single task.\n");
  printf("        Recursive __retarget locks can be built on it directly.\n");
  return 0;
}
