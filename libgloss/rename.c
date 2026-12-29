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

/* POSIX requires the "to"-file to be deleted.  newlib's rename() comes here
   through _rename_r(), so this one must not be called rename() too. */

int _rename(const char *from,const char *to)
{
  char to_dos[PATH_MAX],from_dos[PATH_MAX];
  const char *p;
  LONG err;

  errno = 0;
  if (strlen(to)>=PATH_MAX || strlen(from)>=PATH_MAX) {
    errno = ENAMETOOLONG;
    return -1;
  }

  /* __amigapath() returns NULL on its ENOMEM path, and the conversion can be
     longer than the string handed in, so check both before copying out.
     BOTH paths are converted here, before anything else runs: __amigapath()
     hands back a pointer into ONE static buffer, so two of its results cannot
     be held at the same time -- each has to be copied out as it is made. */
  if ((p = __amigapath(to)) == NULL) {
    errno = ENOMEM;
    return -1;
  }
  if (strlen(p) >= PATH_MAX) {
    errno = ENAMETOOLONG;
    return -1;
  }
  strcpy(to_dos,p);

  if ((p = __amigapath(from)) == NULL) {
    errno = ENOMEM;
    return -1;
  }
  if (strlen(p) >= PATH_MAX) {
    errno = ENAMETOOLONG;
    return -1;
  }
  strcpy(from_dos,p);

  /* TRY THE RENAME BEFORE TOUCHING THE DESTINATION.
     This order is the fix, not an optimisation.  The previous version removed
     'to' first and only then looked at 'from', so a rename that was going to
     FAIL destroyed the destination on its way out:

       Lock(to) ok -> DeleteFile(to) -> Rename(from,to) fails -> return -1

     and the caller, told the call failed, had every reason to believe both
     files were as it left them.  POSIX is explicit that they must be: "if
     rename() fails for any reason other than [EIO], no changes are made to
     either the file hierarchy, or the state of any file described by old or
     new."

     MEASURED on hardware, Lua 5.5.1's files.lua:120-124:
       :120  os.rename(file, otherfile)        succeeds, otherfile = 45 bytes
       :121  assert(not os.rename(file, otherfile))
             'file' is gone, so this rename MUST fail, and upstream asserts
             that it does -- but it deleted otherfile's 45 bytes first, so the
             assert passed over destroyed data
       :123  io.open(otherfile, "ab")          otherfile now genuinely absent,
                                               so it was created at 0 bytes
       :124  writes 11 bytes, which is exactly the appended string alone
       :257  io.lines counted 3 lines, upstream wants 6

     Four reproductions and iotest step 17 all missed it because they did the
     SUCCESSFUL rename only.  The failing one at :121 is what does the damage,
     and it was the one line of that sequence never transcribed into a probe.

     Rename() reports ERROR_OBJECT_EXISTS when the destination is in the way,
     so that error -- and only that error -- is what licenses removing it.
     Any other failure now returns with both files untouched.  A handler that
     reported something else for an occupied destination would make this
     rename FAIL rather than destroy data, which is the safe direction. */
  if (Rename(from_dos,to_dos))
    return 0;

  err = IoErr();

  if (err == ERROR_OBJECT_EXISTS) {
    /* remove 'to'-file, as POSIX requires, now that the rename has told us
       the source is fine and the destination is the only obstacle */
    BOOL deleted;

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
    /* the destination is gone, so the rename that failed on it can go
       through now */
    if (Rename(from_dos,to_dos))
      return 0;

    err = IoErr();
  }

  switch (err) {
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
    case ERROR_OBJECT_EXISTS:  /* either we could not remove it after all, or
                                  it came back between the two calls */
      errno = EIO; break;
    default:
      errno = EIO; break;
  }
  return -1;
}
