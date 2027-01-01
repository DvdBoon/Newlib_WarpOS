/*
 * $Id$
 *
 * Adapted for NewLib3 by Dennis van der Boon in 2019
 */

#include "config.h"
#include <_ansi.h>
#include <_syslist.h>
#include <errno.h>
#include <string.h>
#include <sys/syslimits.h>

#pragma pack(push,2)
#include <proto/dos.h>
#include <dos/dos.h>
#pragma pack(pop)

extern void __seterrno(void);
#include "amigapath.h"

int symlink (const char *path1, const char *path2)
{
  const char *target, *link;
  LONG status;

  if (path1 == NULL || path2 == NULL)
    {
    errno = EFAULT;
    return -1;
    }

  if (strlen(path1) >= PATH_MAX || strlen(path2) >= PATH_MAX)
    {
    errno = ENAMETOOLONG;
    return -1;
    }

  target = __amigapath(path1);
  link = __amigapath(path2);

  status = MakeLink((STRPTR)link,(LONG)target,LINK_SOFT);

  if (status == DOSFALSE)
    {
    __seterrno();
    return -1;
    }

  return 0;
}
