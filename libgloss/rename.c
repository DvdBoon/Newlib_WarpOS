/*
 * POSIX Compatibility Library for AmigaOS
 *
 * Written by Frank Wille <frank@phoenix.owl.de> in 2005
 *
 * $Id$
 *
 * Adapted for NewLib3 by Dennis van der Boon in 2018
 */

#pragma pack(push,2)
#include <dos/dos.h>
#include <dos/dosextens.h>
#include <proto/dos.h>
#pragma pack(pop)

#include <sys/syslimits.h>
#include <string.h>
#include <errno.h>

extern char *__amigapath(const char *path);

/* overwrites vclib-rename(), as POSIX requires the "to"-file to be deleted */

int rename(const char *from,const char *to)
{
  char to_dos[PATH_MAX];
  const char *p;
  BPTR fl;
  LONG err;

  errno = 0;
  if (strlen(to)>=PATH_MAX || strlen(from)>=PATH_MAX) {
    errno = ENAMETOOLONG;
    return -1;
  }

  /* __amigapath() returns NULL on its ENOMEM path, and the conversion can be
     longer than the string handed in, so check both before copying out */
  if ((p = __amigapath(to)) == NULL) {
    errno = ENOMEM;
    return -1;
  }
  if (strlen(p) >= PATH_MAX) {
    errno = ENAMETOOLONG;
    return -1;
  }
  strcpy(to_dos,p);

  /* remove 'to'-file, when existing */
  if (fl = Lock(to_dos,EXCLUSIVE_LOCK)) {
    BOOL deleted;

    UnLock(fl);

    deleted = DeleteFile(to_dos);
    err = IoErr();

    if (!deleted && err == ERROR_DELETE_PROTECTED) {
      struct FileInfoBlock *fib;
      unsigned long oldprot = 0;
      BOOL saved = FALSE;
      BPTR el;

      /* Remember the protection before clearing it.  Zeroing it to force the
         delete and then failing the delete anyway would leave the target with
         everything permitted -- a silent downgrade of a file we did not even
         manage to replace. */
      if ((fib = (struct FileInfoBlock *)AllocDosObject(DOS_FIB,NULL))) {
        if ((el = Lock(to_dos,ACCESS_READ))) {
          if (Examine(el,fib)) {
            oldprot = fib->fib_Protection;
            saved = TRUE;
          }
          UnLock(el);
        }
        FreeDosObject(DOS_FIB,fib);
      }

      /* force deletion of target, ignoring protection */
      SetProtection(to_dos,0);
      deleted = DeleteFile(to_dos);
      err = IoErr();                /* capture before SetProtection clobbers it */

      if (!deleted && saved)
        SetProtection(to_dos,oldprot);
    }

    if (!deleted) {
      switch (err) {
        case ERROR_DELETE_PROTECTED:
          errno = EPERM; break;
        case ERROR_DISK_WRITE_PROTECTED:
          errno = EROFS; break;
        case ERROR_OBJECT_IN_USE:
          errno = EBUSY; break;
        case ERROR_DIRECTORY_NOT_EMPTY:
          errno = ENOTEMPTY; break;
        default:
          errno = EIO; break;
      }
      return -1;
    }
  }
  else {
    if (IoErr() != ERROR_OBJECT_NOT_FOUND) {
      errno = EPERM;
      return -1;
    }
  }

  if ((p = __amigapath(from)) == NULL) {
    errno = ENOMEM;
    return -1;
  }

  if (!Rename(p,to_dos)) {
    switch (IoErr()) {
      case ERROR_DISK_WRITE_PROTECTED:
        errno = EROFS; break;
      case ERROR_OBJECT_IN_USE:
        errno = EBUSY; break;
      case ERROR_DIR_NOT_FOUND:
      case ERROR_OBJECT_NOT_FOUND:
        errno = ENOENT; break;
      case ERROR_INVALID_COMPONENT_NAME:
        errno = EINVAL; break;
      case ERROR_RENAME_ACROSS_DEVICES:
        errno = EXDEV; break;
      case ERROR_OBJECT_EXISTS:  /* shouldn't happen, we just deleted it */
        errno = EIO; break;
      default:
        errno = EIO; break;
    }
    return -1;
  }

  return 0;
}
