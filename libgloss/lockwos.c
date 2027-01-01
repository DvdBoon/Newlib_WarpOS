/*
 * Retargetable locking for WarpOS, on powerpc.library SignalSemaphorePPC.
 *
 * $Id$
 *
 * sys/lock.h:34-35 makes _LOCK_T a "struct __lock *" once
 * _RETARGETABLE_LOCKING is defined, and libc/misc/lock.c:75-78 states that the
 * platform must supply ALL nine static locks and ten routines or "the link
 * will fail with doubly defined symbols".  lib_a-lock.o is not a member of
 * libcwos.a, so these definitions do not clash with newlib's dummy.
 *
 * MUST be compiled with -D_RETARGETABLE_LOCKING, or sys/lock.h:11-12 makes
 * _LOCK_T an int and every signature below is wrong.
 *
 * Measured on hardware 30 Nov 2026 (gate2.exe): ObtainSemaphorePPC (-378)
 * maintains the exec ss_NestCount for one task - two Obtains took it 1 -> 2,
 * three Releases walked it 3 -> 2 -> 1 -> 0 - so acquire_recursive sits
 * directly on it and needs no counter here.  AttemptSemaphorePPC (-384)
 * returned ATTEMPT_SUCCESS on a semaphore the same task already held, and
 * incremented the count, so the non-recursive try below also succeeds in that
 * case.  lock.c:135-139 returns 1 unconditionally, so this is no worse, but it
 * is not a true non-recursive trylock.
 */

#include <stdlib.h>
#include <sys/lock.h>

#pragma pack(push,2)
#include <powerpc/powerpc_protos.h>
#include <powerpc/semaphoresPPC.h>
#pragma pack(pop)

struct __lock {
  struct SignalSemaphorePPC sem;
};

/* All nine that lock.c:95-103 defines, including any this build never
   references: one nothing uses is harmless, a missing one is what lock.c:75-78
   warns about.  mlock.c:1 is "#ifndef MALLOC_PROVIDED" and the installed
   lib_a-mlock.o has no symbols, so __malloc_recursive_mutex is one of those. */
struct __lock __lock___sinit_recursive_mutex;
struct __lock __lock___sfp_recursive_mutex;
struct __lock __lock___atexit_recursive_mutex;
struct __lock __lock___at_quick_exit_mutex;
struct __lock __lock___malloc_recursive_mutex;
struct __lock __lock___env_recursive_mutex;
struct __lock __lock___tz_mutex;
struct __lock __lock___dd_hash_mutex;
struct __lock __lock___arc4random_mutex;
/* Not one of newlib's: for the table of file numbers, see fdflags.h.  */
static struct __lock __fd_mutex;
static struct __lock __new_file_mutex;

static struct __lock *const __lock_statics[] = {
  &__lock___sinit_recursive_mutex,
  &__lock___sfp_recursive_mutex,
  &__lock___atexit_recursive_mutex,
  &__lock___at_quick_exit_mutex,
  &__lock___malloc_recursive_mutex,
  &__lock___env_recursive_mutex,
  &__lock___tz_mutex,
  &__lock___dd_hash_mutex,
  &__lock___arc4random_mutex,
  &__fd_mutex,
  &__new_file_mutex
};

#define LOCK_STATICS (sizeof __lock_statics / sizeof __lock_statics[0])

void __retarget_lock_init (_LOCK_T *lock)
{
  struct __lock *l;

  if (!lock)
    return;
  *lock = NULL;
  if ((l = malloc(sizeof *l)))
    {
      if (InitSemaphorePPC(&l->sem) == SSPPC_SUCCESS)
        *lock = l;
      else
        free(l);
    }
}

void __retarget_lock_init_recursive (_LOCK_T *lock)
{
  __retarget_lock_init(lock);
}

void __retarget_lock_close (_LOCK_T lock)
{
  if (lock)
    {
      FreeSemaphorePPC(&lock->sem);
      free(lock);
    }
}

void __retarget_lock_close_recursive (_LOCK_T lock)
{
  __retarget_lock_close(lock);
}

void __retarget_lock_acquire (_LOCK_T lock)
{
  if (lock)
    ObtainSemaphorePPC(&lock->sem);
}

void __retarget_lock_acquire_recursive (_LOCK_T lock)
{
  if (lock)
    ObtainSemaphorePPC(&lock->sem);
}

int __retarget_lock_try_acquire (_LOCK_T lock)
{
  if (!lock)
    return 0;
  return AttemptSemaphorePPC(&lock->sem) == ATTEMPT_SUCCESS;
}

int __retarget_lock_try_acquire_recursive (_LOCK_T lock)
{
  return __retarget_lock_try_acquire(lock);
}

void __retarget_lock_release (_LOCK_T lock)
{
  if (lock)
    ReleaseSemaphorePPC(&lock->sem);
}

void __retarget_lock_release_recursive (_LOCK_T lock)
{
  if (lock)
    ReleaseSemaphorePPC(&lock->sem);
}

void __fd_lock (void)
{
  ObtainSemaphorePPC(&__fd_mutex.sem);
}

void __fd_unlock (void)
{
  ReleaseSemaphorePPC(&__fd_mutex.sem);
}

void __new_file_lock (void)
{
  ObtainSemaphorePPC(&__new_file_mutex.sem);
}

void __new_file_unlock (void)
{
  ReleaseSemaphorePPC(&__new_file_mutex.sem);
}

/* The static locks must exist before anything acquires one.  The .init list
   runs ascending by priority - startupwos.c:256 passes flag -1, so :175
   inverts the key for the descending walk at :167-192 - and __initmalloc
   (malloc.c:77) is 110, the earliest hook that existed, so 100 precedes all of
   them.  Nothing here allocates: the nine are static storage.  The .fini list
   is descending, so 100 frees them after every other teardown. */

void __init_locks (void)
{
  unsigned int i;

  for (i = 0; i < LOCK_STATICS; i++)
    InitSemaphorePPC(&__lock_statics[i]->sem);
}

void __exit_locks (void)
{
  unsigned int i;

  for (i = 0; i < LOCK_STATICS; i++)
    FreeSemaphorePPC(&__lock_statics[i]->sem);
}

  static void *const __hunkctor_init_locks[2]
  __attribute__((section(".init"), used)) = { (void *) __init_locks, (void *) 100 };
  static void *const __hunkctor_fini_locks[2]
  __attribute__((section(".fini"), used)) = { (void *) __exit_locks, (void *) 100 };
