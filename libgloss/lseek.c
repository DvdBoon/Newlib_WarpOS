/*
 * $Id$
 *
 * Adapted for NewLib3 by Dennis van der Boon in 2019
 */

#include "config.h"
#include "fdflags.h"
#include <_ansi.h>
#include <_syslist.h>
#include <errno.h>
#include <unistd.h>
#include <stdio.h>

#pragma pack(push,2)
#include <proto/dos.h>
#include <dos/dos.h>
#pragma pack(pop)

extern void __seterrno(void);
extern int * __fp;
extern int __maxfd;

off_t _lseek (int fd, off_t ptr, int dir)
{
  int r;
  FILE * fp;

  if (fd >= __maxfd || fd < 0 || !(fp = (FILE *)__fp[fd]))
  {
    errno = EBADF;
    return EOF;
  }

  /* _handle is only a FileHandle for an ordinary file.  A socket keeps its
     AmiTCP number there (socket2fd.c:46) and a directory keeps a Lock
     (FDFL_DIRLOCK, fdflags.h:13); Seek() may be handed neither.  read.c:37-57
     is the pattern, and EBADF for the dirlock case is read.c:53's choice. */
  if (fp->_fdflags & FDFL_SOCKET)
  {
    errno = ESPIPE;
    return (off_t)EOF;
  }

  if (fp->_fdflags & FDFL_DIRLOCK)
  {
    errno = EBADF;
    return (off_t)EOF;
  }

  if (Seek(fp->_handle, ptr, dir==SEEK_SET?OFFSET_BEGINNING:
                     dir==SEEK_END?OFFSET_END:OFFSET_CURRENT)!=EOF)
    if ((r=Seek(fp->_handle, 0, OFFSET_CURRENT))!=EOF)
       return (off_t)r;
   __seterrno();
   return EOF;
}

