/*
 * $Id$
 *
 * Adapted for NewLib3 by Dennis van der Boon in 2019
 */

#include "config.h"
#include <_ansi.h>
#include <_syslist.h>
#include <errno.h>

#pragma pack(push,2)
#include <dos/dos.h>
#include <dos/dosextens.h>
#include <proto/dos.h>
#pragma pack(pop)

extern char *__amigapath(const char *path);
extern void __seterrno(void);

int _unlink (char *name)
{
  if((name=__amigapath(name))==NULL)
    return -1;

  if(DeleteFile((char *)name))
    return 0;
  else
    {
    __seterrno();
    return -1;
    }
}

//int remove(const char *name) __attribute__((alias("unlink")));

/* rmdir() used to be an alias for unlink(), so it deleted files as happily as
   directories.  POSIX wants ENOTDIR for a non-directory.
   unlink() stays permissive on purpose: libcwos.a's remove() reaches it
   through _unlink_r with no rmdir anywhere in that chain, so libstdc++, lua,
   lualib50 and png - all of which import remove() - would change behaviour if
   unlink() started refusing directories. */

int rmdir (const char *name)
{
  struct FileInfoBlock fib;	/* longword-aligned */
  STRPTR cpath;
  BPTR lock;

  if (name == NULL)
    {
    errno = EFAULT;
    return -1;
    }

  if ((cpath = (STRPTR)__amigapath(name)) == NULL)
    return -1;			/* __amigapath() has set errno */

  if ((lock = Lock(cpath, SHARED_LOCK)) == 0)
    {
    __seterrno();
    return -1;
    }

  if (!Examine(lock, &fib))
    {
    __seterrno();
    UnLock(lock);
    return -1;
    }

  /* __stdiowin.c:173 treats a negative fib_DirEntryType as a plain file, the
     same test dir.c:64 and open.c:155 use. */

  if (fib.fib_DirEntryType < 0)
    {
    UnLock(lock);
    errno = ENOTDIR;
    return -1;
    }

  UnLock(lock);

  if (DeleteFile(cpath))
    return 0;

  __seterrno();
  return -1;
}
