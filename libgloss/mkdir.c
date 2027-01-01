/*
 * $Id$
 *
 * Adapted for NewLib3 by Dennis van der Boon in 2019
 */

#include <sys/types.h>
#include <sys/stat.h>
#include <string.h>
#include <errno.h>
#include <sys/syslimits.h>

#pragma pack(push,2)
#include <proto/dos.h>
#pragma pack(pop)

#include "prot.h"

#include "amigapath.h"
extern void __seterrno(void);

int mkdir(const char *name, mode_t mode)
{
  /* A copy: the slash at the end goes, and name can be the caller's own.  */
  char dos_name[PATH_MAX];
  const char *converted;
  BPTR fl;
  int ret;
  int len;

  if (name == NULL)
    {
    errno = EFAULT;
    return -1;
    }

  if (strlen(name) >= PATH_MAX)
    {
    errno = ENAMETOOLONG;
    return -1;
    }

  if ((converted = __amigapath(name)) == NULL)
    return -1;			/* __amigapath() has set errno */
  strcpy(dos_name,converted);

  len = strlen(dos_name);

  /* One slash at the end says nothing, but "/" and "dir//" are drawers above.  */
  if (len > 1 && dos_name[len-1] == '/' && dos_name[len-2] != '/' && dos_name[len-2] != ':')
    dos_name[--len] = '\0';

  /* No name for a new drawer, as in "." and "..".  */
  if (len == 0 || dos_name[len-1] == '/' || dos_name[len-1] == ':')
    {
    if ((fl=Lock((STRPTR)dos_name,SHARED_LOCK)))
      {
      UnLock(fl); errno = EEXIST;
      }
    else
      __seterrno();
    return -1;
    }

  if ((fl=CreateDir((STRPTR)dos_name)))
    {
    /* POSIX: mkdir()'s mode is modified by the file mode creation mask.
       chmod() must NOT mask (it sets the mode exactly, chmod.c:25), so the
       masking belongs here -- open.c:205 does the same with the same helper.
       Before this, mkdir(p,0777) under umask 0022 produced 0777. */
    UnLock(fl); ret=__set_prot(dos_name,__get_masked_prot(mode));
    }
  else
    {
    __seterrno(); ret=-1;
    }
  return ret;
}
