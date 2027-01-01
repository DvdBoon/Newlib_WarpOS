/*
 * POSIX Compatibility Library for AmigaOS
 *
 * Written by Frank Wille <frank@phoenix.owl.de> in 2003
 *
 * $Id$
 *
 * Adapted for NewLib3 by Dennis van der Boon in 2019
 */


#include <errno.h>
#include "prot.h"

#pragma pack(push,2)
#include <dos/dos.h>
#include <proto/dos.h>
#pragma pack(pop)

#include "amigapath.h"
#include "fdflags.h"

/* The handle of a new file that is still open, from number *FD on, or 0.  */
static BPTR next_new_file(int *fd)
{
  BPTR handle = 0;

  __fd_lock();
  while (*fd < __maxfd && !handle)
    {
    FILE *fp = (FILE *)__fp[(*fd)++];

    if (fp && (fp->_fdflags & (FDFL_MODESET | FDFL_OPENING)) == FDFL_MODESET)
      handle = (BPTR)fp->_handle;
    }
  __fd_unlock();
  return handle;
}

/* open() leaves the mode of a new file to close().  If PATH is such a file and
   still open, tell close() to give it MODE, and return 1.  The caller holds
   __new_file_lock(), so that no handle goes away.  */
static int change_new_file(const char *path, mode_t mode)
{
  BPTR lock = 0, other, handle;
  int fd = 0, found = 0, i;

  while ((handle = next_new_file(&fd)))
    if ((lock || (lock = Lock((STRPTR)path, SHARED_LOCK)))
        && (other = DupLockFromFH(handle)))
      {
      if (SameLock(lock, other) == LOCK_SAME)
        {
        __fd_lock();
        for (i = 0; i < __maxfd; ++i)
          if (__fp[i] && (BPTR)((FILE *)__fp[i])->_handle == handle)
            ((FILE *)__fp[i])->_amode = (int)mode;
        __fd_unlock();
        found = 1;
        }
      UnLock(other);
      }

  if (lock)
    UnLock(lock);
  return found;
}

int chmod(const char *path,mode_t mode)
{
  int result = 0;

  errno = 0;
  STRPTR cpath = (STRPTR)__amigapath(path);

  if (cpath == NULL)
    return -1;			/* __amigapath() has set errno */

  /* The blanket "errno = EACCES" that used to be here is gone: __set_prot()
     now calls __seterrno(), so the real DOS error arrives -- ENOENT for a
     missing path rather than "permission denied" for everything.  EACCES is
     still what a genuinely protected file produces, through open.c:68-70's
     ERROR_*_PROTECTED entries. */
  __new_file_lock();
  if (__set_prot((STRPTR)cpath, mode) < 0)
    result = -1;		/* __set_prot() has set errno */
  else if (change_new_file((const char *)cpath, mode) && (mode & 0600) != 0600)
    {
    /* The program can still have to read and write it, until close().  */
    __set_prot((STRPTR)cpath, mode | 0600);
    errno = 0;
    }
  __new_file_unlock();

  return result;
}
