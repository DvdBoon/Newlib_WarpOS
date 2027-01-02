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
#include <fcntl.h>
#include "prot.h"

#pragma pack(push,2)
#include <dos/dos.h>
#include <proto/dos.h>
#pragma pack(pop)

#include "amigapath.h"
#include "fdflags.h"

/* What the program may still do with an open file.  */
static mode_t rights(const FILE *fp)
{
  int how = fp->_fcntl & O_ACCMODE;

  return how == O_RDONLY ? 0400 : how == O_WRONLY ? 0200 : 0600;
}

/* The handle of an open file, from number *FD on, that MODE takes a right away
   from or that has one of FLAGS; or 0.  */
static BPTR next_file(int *fd, mode_t mode, int flags)
{
  BPTR handle = 0;

  __fd_lock();
  while (*fd < __maxfd && !handle)
    {
    FILE *fp = (FILE *)__fp[(*fd)++];

    if (fp && (fp->_fdflags & (FDFL_FILE | FDFL_OPENING)) == FDFL_FILE
        && ((fp->_fdflags & flags) || (rights(fp) & ~mode)))
      handle = (BPTR)fp->_handle;
    }
  __fd_unlock();
  return handle;
}

/* Give PATH the mode MODE.  POSIX looks at the mode in open() only, AmigaDOS
   at every Write().  So a right that an open file of this program still needs
   stays, and close() takes it away.  FLAGS is FDFL_MODESET to change what
   close() was going to set, too.  The caller holds __new_file_lock(), so that
   no handle goes away.  */
int __set_mode(const char *path, mode_t mode, int flags)
{
  BPTR lock = 0, other, handle;
  mode_t keep = 0;
  int fd = 0, i, result;

  while ((handle = next_file(&fd, mode, flags))
         && (lock || (lock = Lock((STRPTR)path, SHARED_LOCK))))
    if ((other = DupLockFromFH(handle)))
      {
      if (SameLock(lock, other) == LOCK_SAME)
        {
        __fd_lock();
        for (i = 0; i < __maxfd; ++i)
          {
          FILE *fp = (FILE *)__fp[i];

          if (fp && (fp->_fdflags & FDFL_FILE) && (BPTR)fp->_handle == handle)
            {
            fp->_fdflags |= FDFL_CHMOD;
            keep |= rights(fp);
            }
          }
        __fd_unlock();
        }
      UnLock(other);
      }
  if (lock)
    UnLock(lock);

  result = __set_prot((char *)path, mode | keep);

  if (keep)
    {
    __fd_lock();
    for (i = 0; i < __maxfd; ++i)
      {
      FILE *fp = (FILE *)__fp[i];

      if (!fp || !(fp->_fdflags & FDFL_CHMOD))
        continue;
      fp->_fdflags &= ~FDFL_CHMOD;
      if (result < 0)
        continue;
      fp->_amode = (int)mode;
      if (rights(fp) & ~mode)
        fp->_fdflags |= FDFL_MODESET;
      else
        fp->_fdflags &= ~FDFL_MODESET;
      }
    __fd_unlock();
    }
  return result;
}

int chmod(const char *path,mode_t mode)
{
  int result;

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
  result = __set_mode((const char *)cpath, mode, FDFL_MODESET);
  __new_file_unlock();

  return result;
}
