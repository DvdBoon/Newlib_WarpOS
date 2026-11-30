/*
 * $Id$
 *
 * Adapted for NewLib3 by Dennis van der Boon in 2019
 */

#include "config.h"
#include <_ansi.h>
#include <_syslist.h>
#include <errno.h>
#include <sys/types.h>
#include <string.h>

#pragma pack(push,2)
#include <dos/dos.h>
#include <dos/dosextens.h>
#include <proto/dos.h>
#include <proto/exec.h>
#pragma pack(pop)

extern char *__amigapath(const char *path);
extern void __seterrno(void);

int readlink (const char *origpath, char *buf, size_t bufsize)
{
  APTR oldwin,*wptr=&((struct Process *)FindTask(NULL))->pr_WindowPtr;
  struct DevProc *dp = NULL;
  int retval = -1;

  STRPTR path = (STRPTR)__amigapath(origpath);

  if (path == NULL)
    return retval;		/* __amigapath() has set errno */

  /* avoid possible dos-requesters, as stat.c:36 does */

  oldwin=*wptr; *wptr=(APTR)retval;

  /* dos.library/ReadLink() wants "lock this path is relative to on the
     filesystem" - a BPTR lock.  This used to pass a FileHandle from
     Open(path,MODE_OLDFILE) and then release it with UnLock().
     GetDeviceProc() returns that lock in dvp_Lock, paired with the dvp_Port
     ReadLink() also wants, so no handle of our own is needed. */

  if ((dp = GetDeviceProc(path, NULL)) == NULL)
    errno = EINVAL;
  else
    {
    /* The autodoc declares BOOL ReadLink(...) and documents the result as
       "Success - boolean", so this is a flag and not a length. */

    if (ReadLink(dp->dvp_Port, dp->dvp_Lock, path, (STRPTR)buf, bufsize))
      retval = strlen(buf);
    else
      {
      __seterrno();
      retval = -1;
      }

    FreeDeviceProc(dp);
    }

  *wptr=oldwin;

  return retval;
}
