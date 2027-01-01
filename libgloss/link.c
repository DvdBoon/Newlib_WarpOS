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

int _link (char *existing, char *new)
{
  const char *existing_dos, *new_dos;
  BPTR existing_path_lock = 0;
  LONG status;

  if (existing == NULL || new == NULL)
    {
    errno=EFAULT;
    return -1;
    }

  if (strlen(existing) >= PATH_MAX || strlen(new) >= PATH_MAX)
    {
    errno = ENAMETOOLONG;
    return -1;
    }

  existing_dos = __amigapath(existing);
  new_dos = __amigapath(new);

  existing_path_lock = Lock((STRPTR)existing_dos,SHARED_LOCK);

  if (existing_path_lock == 0)
    {
    __seterrno();
    return -1;
    }

  status = MakeLink((STRPTR)new_dos,existing_path_lock,LINK_HARD);

  if (status == DOSFALSE)
    {
    __seterrno();
    UnLock(existing_path_lock);
    return -1;
    }

  UnLock(existing_path_lock);
  return 0;
}
