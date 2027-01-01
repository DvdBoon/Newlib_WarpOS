/*
 * Are two names the same file?  For equivalent() and copy_file() of libstdc++.
 *
 * st_dev and st_ino can't tell: st_ino is fib_DiskKey, and there are disks
 * where that is one number for all files of a partition.
 */

#include <_ansi.h>
#include <_syslist.h>
#include <stddef.h>

#pragma pack(push,2)
#include <dos/dos.h>
#include <proto/dos.h>
#pragma pack(pop)

#include "amigapath.h"
extern void __seterrno(void);

/* 1: the same, 0: not the same, -1: not known, with the reason in errno.  */
int __samefile(const char *name1, const char *name2)
{
  BPTR lock1, lock2;
  int same = -1;

  if ((name1 = __amigapath(name1)) == NULL
      || (name2 = __amigapath(name2)) == NULL)
    return -1;

  if ((lock1 = Lock((STRPTR)name1, SHARED_LOCK)) == 0)
    {
    __seterrno();
    return -1;
    }

  if ((lock2 = Lock((STRPTR)name2, SHARED_LOCK)) == 0)
    __seterrno();
  else
    {
    same = SameLock(lock1, lock2) == LOCK_SAME;
    UnLock(lock2);
    }

  UnLock(lock1);
  return same;
}
