/*
 * $Id$
 *
 * Adapted for NewLib3 by Dennis van der Boon in 2019
 */

#include "config.h"
#include <_ansi.h>
#include <_syslist.h>
#include <errno.h>
#include <stdio.h>
#include <sys/syslimits.h>

#pragma pack(push,2)
#include <proto/dos.h>
#pragma pack(pop)

#include "bsdsocket.h"
#include "prot.h"

extern void __seterrno(void);
extern int __maxfd;
extern int * __fp;

void __close_socket(int s);

int _close(int file)
{
  int r;
  FILE * fp;	
  if (file < __maxfd && file > 2)
    {
    if (fp = (FILE *)__fp[file])
      {
      if (fp->_nestcnt)
        {
        fp->_nestcnt--;
        return 0;
        }
      if (fp->_fdflags & FDFL_SOCKET)
        __close_socket(fp->_handle);
      else
        {
        /* open() stored the mode in _amode and set FDFL_MODESET rather than
           applying it there: open.c:200-201 notes the protection cannot be set
           while the file is open, or our own write access goes with it.
           NameFromFH needs the handle, so the name is taken before Close and
           the protection applied after.  Failing to recover the name or to set
           the protection does not fail the close - the file is shut either
           way, and returning -1 here would be worse than a wrong mode. */
        char namebuf[PATH_MAX];
        int  havename = 0;

        if (fp->_fdflags & FDFL_MODESET)
          havename = NameFromFH(fp->_handle, (STRPTR)namebuf,
                                (LONG)sizeof namebuf) ? 1 : 0;

        r = Close(fp->_handle);
	if (!r)
          {
          __seterrno();
          return -1;
          }

        if (havename)
          {
          /* The comment above says a failure to set the protection must not
             fail the close, and this call's result is deliberately discarded.
             Now that __set_prot() sets errno, discarding the result is not
             enough: without this save/restore a SUCCESSFUL close() would
             return 0 with errno set, which is exactly the defect fixed in
             select.c where usleep(0) left EINVAL behind. */
          int saved_errno = errno;

          __set_prot(namebuf, (mode_t)fp->_amode);
          errno = saved_errno;
          }
        }
        fp->_handle = 0;
        fp->_fdflags = 0;
        fp->_fcntl = 0;
        fp->_amode = 0;
        __fp[file] = 0;
        return 0;
      }
    }
  if (file >= 0 && file <= 2)
    return 0;
  errno = ENOENT;
  return -1;
}
