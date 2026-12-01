/*
 * $Id$
 *
 * Adapted for NewLib3 by Dennis van der Boon in 2018
 */

#include "config.h"
#include <_ansi.h>
#include <_syslist.h>
#include <errno.h>
#include <sys/types.h>

#pragma pack(push,2)
#include <dos/dos.h>
#include <proto/dos.h>
#pragma pack(pop)

extern void __seterrno(void);
extern char *__amigapath(const char *path);

int _chown (const char *path, uid_t owner, gid_t group) __attribute__((alias("chown")));

int
chown (const char *path,
        uid_t owner,
        gid_t group)

{
  struct FileInfoBlock fib;  /* long-word aligned! */
  BPTR lock;
  STRPTR cpath = (STRPTR)__amigapath(path);

  /* Unchecked, this NULL went into Lock() -- and worse, the Lock would fail
     and :54-56's __seterrno() would REPLACE the ENOMEM that __amigapath() had
     set (__stdiowin.c:55) with whatever IoErr() held.  So the caller lost both
     the guard and the right errno. */
  if (cpath == NULL)
    return -1;			/* ENOMEM is already set */

  if (lock = Lock(cpath,ACCESS_READ)) {
    if (Examine(lock,&fib)) {
      if (owner == (uid_t)-1)
        owner = (uid_t)fib.fib_OwnerUID;
      if (group == (gid_t)-1)
        group = (gid_t)fib.fib_OwnerGID;
      if (SetOwner(cpath,(((LONG)owner&0xffff)<<16)|((LONG)group&0xffff))) {
        UnLock(lock);
        errno = 0;
        return 0;
      }
      else {
      __seterrno();
      UnLock(lock);		/* SetOwner() failed: do not leak the lock */
      }
    }
    else {
    __seterrno();
    UnLock(lock);
    }
  }
  else {
  __seterrno();
  }
  return -1;
}

