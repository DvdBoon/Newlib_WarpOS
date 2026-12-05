/*
 * POSIX Compatibility Library for AmigaOS
 *
 * Written by Frank Wille <frank@phoenix.owl.de> in 2005
 *
 * $Id$
 *
 * Adapted for NewLib3 by Dennis van der Boon in 2019
 */

#pragma pack(push,2)
#include <dos/dosextens.h>
#include <proto/dos.h>
#pragma pack(pop)

#include <errno.h>
#include <stdio.h>
#include "fdflags.h"

extern int * __fp;
extern int __maxfd;

int fsync(int fd)
{
  struct FileHandle *fh;
  FILE * fp;
  
  if (fd >= __maxfd || fd < 0 || !(fp = (FILE *)__fp[fd]))
  {
    errno = EBADF; 
    return -1;
  }

  if (fp->_fdflags & FDFL_SOCKET)
  {
  errno = EINVAL;
  return -1;
  }

  /* open.c:162-163 stored a DIRECTORY's Lock() in _handle, not a FileHandle
     (fdflags.h:13).  Without this the cast below reads fh_Type out of a
     struct FileLock and DoPkt() sends ACTION_FLUSH to whatever that word
     happens to be.  POSIX allows fsync() on a directory and there is nothing
     buffered to flush, so 0 is the answer -- not the socket branch's EINVAL. */
  if (fp->_fdflags & FDFL_DIRLOCK)
    return 0;

  if(fh = (struct FileHandle *)fp->_handle)
    DoPkt(((struct FileHandle *)BADDR(fh))->fh_Type,ACTION_FLUSH,0,0,0,0,0);
  return 0;
}
