/*
 * $Id$
 *
 * Adapted for NewLib3 by Dennis van der Boon in 2019
 */

#include "config.h"
#include <_ansi.h>
#include <_syslist.h>
#include <sys/stat.h>
#include <fcntl.h>
#include <unistd.h>
#include <errno.h>

#pragma pack(push,2)
#include <dos/dos.h>
#include <dos/dosextens.h>
#include <proto/dos.h>
#pragma pack(pop)

#include "prot.h"

extern char *__amigapath(const char *path);
extern void __seterrno(void);

int access (const char *name,int mode)
{
  struct FileInfoBlock *fib;
  BPTR lock;
  mode_t m;

  if((name=__amigapath(name))==NULL)
    return -1;

  /* ACCESS_READ always.  access() asks what is permitted, not what can be
     opened exclusively: an ACCESS_WRITE lock fails while any other task holds
     the object, which is not an answer about permission. */
  if ((lock = Lock((char *)name,ACCESS_READ)) == 0l)
    {
    __seterrno();
    return -1;
    }

  /* F_OK (0) asks only whether it exists, and the Lock answered that. */
  if ((mode & (R_OK|W_OK|X_OK)) == 0)
    {
    UnLock(lock);
    return 0;
    }

  if ((fib = (struct FileInfoBlock *)AllocDosObject(DOS_FIB,NULL)) == NULL)
    {
    UnLock(lock);
    __seterrno();
    return -1;
    }

  if (!Examine(lock,fib))
    {
    __seterrno();
    FreeDosObject(DOS_FIB,fib);
    UnLock(lock);
    return -1;
    }

  /* the same conversion stat() reports through __mystat(), so access() and
     stat() cannot disagree about the same object */
  m = __prot2mode(fib->fib_Protection);
  FreeDosObject(DOS_FIB,fib);
  UnLock(lock);

  if (((mode & R_OK) && !(m & 0400)) ||
      ((mode & W_OK) && !(m & 0200)) ||
      ((mode & X_OK) && !(m & 0100)))
    {
    errno = EACCES;
    return -1;
    }

  return 0;
}
