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
extern int __stdin;
extern int __stdout;

FILE *__sfp(struct _reent *);
void __close_socket(int s);

/* A stream gives up its descriptor while dup() copies of it are open.
   fclose() frees its FILE and freopen() gives it another handle, so the
   copies get a FILE of their own.  */
static int split_copies(FILE *fp)
{
  FILE *raw = __sfp(_REENT);

  if (!raw)
    return -1;
  raw->_handle = fp->_handle;
  raw->_amode = fp->_amode;
  raw->_fdflags = fp->_fdflags;
  raw->_open_flags = fp->_open_flags;
  raw->_fcntl = fp->_fcntl;
  raw->_nestcnt = fp->_nestcnt - 1;
  for (int i = 0; i < __maxfd; ++i)
    if (__fp[i] == (int)fp)
      __fp[i] = (int)raw;
  fp->_handle = 0;
  fp->_amode = 0;
  fp->_fdflags = 0;
  fp->_fcntl = 0;
  fp->_nestcnt = 0;
  return 0;
}

int _close(int file)
{
  int r;
  FILE * fp;	
  if (file >= 0 && file < __maxfd)
    {
    if (fp = (FILE *)__fp[file])
      {
      if (fp->_nestcnt)
        {
        if (fp->_flags == 1 || fp->_file != file)
          fp->_nestcnt--;
        else if (split_copies(fp) < 0)
          return -1;
        __fp[file] = 0;
        return 0;
        }
      /* The Shell closes its own handles; only the number is given back.  */
      if (!(fp->_fdflags & (FDFL_SOCKET | FDFL_DIRLOCK))
          && (fp->_handle == __stdin || fp->_handle == __stdout))
        {
        fp->_handle = 0;
        fp->_fdflags = 0;
        fp->_fcntl = 0;
        __fp[file] = 0;
        if (fp->_flags == 1)
          release_raw_file(fp);
        return 0;
        }
      if (fp->_fdflags & FDFL_SOCKET)
        __close_socket(fp->_handle);
      else if (fp->_fdflags & FDFL_DIRLOCK)
        {
        /* open.c:180-181 puts a DIRECTORY's Lock() in _handle, not a
           FileHandle - fdflags.h:13 says so in as many words.  Close()
           reads fh_Type, the handler's MsgPort, out of what is really a
           struct FileLock and sends a DOS packet to a garbage address,
           which wedges the machine.  UnLock() is the matching call and
           reports no status, so there is nothing to test here.
           Every other consumer of the flag already guards it:
           ftruncate.c:40, lseek.c:45, read.c:50, write.c:51,
           select.c:147 and :181.  This was the last unguarded site. */
        UnLock(fp->_handle);
        }
      else
        {
        /* open() stored the mode in _amode and set FDFL_MODESET rather than
           applying it there: open.c:200-201 notes the protection cannot be set
           while the file is open, or our own write access goes with it.
           NameFromFH needs the handle, so the name is taken before Close and
           the protection applied after.  Failing to recover the name or to set
           the protection does not fail the close - the file is shut either
           way, and returning -1 here would be worse than a wrong mode.
           A file from tmpfile() is deleted instead: AmigaDOS refuses that
           while it is open. */
        char namebuf[PATH_MAX];
        int  havename = 0;

        if (fp->_fdflags & (FDFL_MODESET | FDFL_DELETE))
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

          if (fp->_fdflags & FDFL_DELETE)
            DeleteFile((STRPTR)namebuf);
          else
            __set_prot(namebuf, (mode_t)fp->_amode);
          errno = saved_errno;
          }
        }
        fp->_handle = 0;
        fp->_fdflags = 0;
        fp->_fcntl = 0;
        fp->_amode = 0;
        __fp[file] = 0;
        if (fp->_flags == 1)
          release_raw_file(fp);
        return 0;
      }
    }
  if (file >= 0 && file <= 2)
    return 0;
  errno = ENOENT;
  return -1;
}
