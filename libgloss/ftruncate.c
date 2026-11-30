/*
 * $Id$
 *
 * Adapted for NewLib3 by Dennis van der Boon in 2019
 */


#include "config.h"
#include "fdflags.h"
#include <sys/stat.h>
#include <fcntl.h>
#include <stdio.h>
#include <errno.h>

#pragma pack(push,2)
#include <dos/dos.h>
#include <proto/dos.h>
#pragma pack(pop)

extern int * __fp;
extern int __maxfd;

extern void __seterrno(void);


int ftruncate(int fd, int newsize)
{
  FILE * fp;

  if (fd >= __maxfd || fd < 0 || !(fp = (FILE *)__fp[fd]))
  {
    errno = EBADF;
    return -1;
  }

  /* _handle holds an AmiTCP socket number for a socket (socket2fd.c:46) and a
     Lock for a directory (FDFL_DIRLOCK, fdflags.h:13).  SetFileSize() may be
     handed neither; POSIX gives EINVAL for a descriptor that cannot be
     truncated.  read.c:37-57 is the pattern this follows. */
  if (fp->_fdflags & (FDFL_SOCKET | FDFL_DIRLOCK))
  {
    errno = EINVAL;
    return -1;
  }

  int result = SetFileSize(fp->_handle,newsize,OFFSET_BEGINNING);
  if (result != -1)
    return 0;
  else
    {
    __seterrno();
    return(result);
    }
}
