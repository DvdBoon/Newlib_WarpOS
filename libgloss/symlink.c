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
extern char *__amigapath(const char *path);

int symlink (const char *path1, const char *path2)
{
  /* __amigapath() keeps one static buffer and frees it on every call, so the
     first conversion has to be copied out before the second one runs. */
  char target[PATH_MAX];
  const char *converted;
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

  if ((converted = __amigapath(path1)) == NULL)
    return -1;			/* __amigapath() has set errno */
  strcpy(target,converted);

  if ((converted = __amigapath(path2)) == NULL)
    return -1;

  status = MakeLink((STRPTR)converted,(LONG)target,LINK_SOFT);

  if (status == DOSFALSE)
    {
    __seterrno();
    return -1;
    }

  return 0;
}
