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
#pragma pack(pop)

extern char *__amigapath(const char *path);

int chmod(const char *path,mode_t mode)
{
  errno = 0;
  STRPTR cpath = (STRPTR)__amigapath(path);

  /* __amigapath() returns NULL when its strdup() fails, having set ENOMEM
     itself (__stdiowin.c:52-57).  This went straight into __set_prot() and on
     into SetProtection() as a NULL STRPTR; what dos.library does with that I
     have not checked.  Its siblings all guard it -- access.c, stat.c,
     symlink.c, unlink.c, rename.c, truncate.c, utime.c. */
  if (cpath == NULL)
    return -1;			/* ENOMEM is already set */

  /* The blanket "errno = EACCES" that used to be here is gone: __set_prot()
     now calls __seterrno(), so the real DOS error arrives -- ENOENT for a
     missing path rather than "permission denied" for everything.  EACCES is
     still what a genuinely protected file produces, through open.c:68-70's
     ERROR_*_PROTECTED entries. */
  if (__set_prot((STRPTR)cpath, mode) < 0)
    return -1;			/* __set_prot() has set errno */

  return 0;
}
