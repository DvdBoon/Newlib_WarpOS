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
   copies get RAW, a FILE of their own.  The caller holds __fd_lock().  */
static void split_copies(FILE *fp, FILE *raw)
{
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
}

/* The number FILE goes to NEXT, or to the file that has the number FROM, or
   is free again.  The caller holds __fd_lock().  */
static int pass_fd(int file, int from, FILE *next)
{
  if (from >= 0 && (next = (FILE *)__fp[from]))
    next->_nestcnt++;
  __fp[file] = (int)next;
  if (from < 0 || next)
    return 0;
  errno = EBADF;
  return -1;
}

/* Close FILE.  dup2() passes its number on with FROM or NEXT, so that no other
   thread can get it in between; otherwise these are -1 and NULL.  */
int __close_fd(int file, int from, FILE *next)
{
  int r;
  FILE *fp, *raw = NULL;
  if (file >= 0 && file < __maxfd)
    {
    __fd_lock();
    while ((fp = (FILE *)__fp[file]) && fp->_nestcnt
           && fp->_flags != 1 && fp->_file == file && !raw)
      {
      __fd_unlock();      /* __sfp takes stdio's lock */
      if (!(raw = __sfp(_REENT)))
        return -1;
      __fd_lock();
      }
    r = 1;
    if (fp && (fp->_fdflags & FDFL_OPENING))
      {
      errno = EBUSY;
      r = -1;
      }
    else if (fp && fp->_nestcnt)
      {
      if (fp->_flags == 1 || fp->_file != file)
        fp->_nestcnt--;
      else
        {
        split_copies(fp, raw);
        raw = NULL;
        }
      r = pass_fd(file, from, next);
      }
    else if (!fp && (from >= 0 || next))
      r = pass_fd(file, from, next);
    __fd_unlock();
    if (raw)
      release_raw_file(raw);
    if (r <= 0)
      return r;
    if (fp)
      {
      /* The Shell closes its own handles; only the number is given back.  */
      if (!(fp->_fdflags & (FDFL_SOCKET | FDFL_DIRLOCK))
          && (fp->_handle == __stdin || fp->_handle == __stdout))
        {
        fp->_handle = 0;
        fp->_fdflags = 0;
        fp->_fcntl = 0;
        __fd_lock();
        r = pass_fd(file, from, next);
        __fd_unlock();
        if (fp->_flags == 1)
          release_raw_file(fp);
        return r;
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
        int  flags;

        /* chmod() in another thread can be looking at the handle.  It must
           not any more, and it waits if the mode is set below.  */
        __new_file_lock();
        flags = fp->_fdflags;
        fp->_fdflags &= ~(FDFL_FILE | FDFL_MODESET);
        if (!(flags & FDFL_MODESET))
          __new_file_unlock();

        if (flags & (FDFL_MODESET | FDFL_DELETE))
          havename = NameFromFH(fp->_handle, (STRPTR)namebuf,
                                (LONG)sizeof namebuf) ? 1 : 0;

        r = Close(fp->_handle);
	if (!r)
          {
          __seterrno();
          if (flags & FDFL_MODESET)
            __new_file_unlock();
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

          if (flags & FDFL_DELETE)
            DeleteFile((STRPTR)namebuf);
          else
            __set_mode(namebuf, (mode_t)fp->_amode, 0);
          errno = saved_errno;
          }

        if (flags & FDFL_MODESET)
          __new_file_unlock();
        }
        fp->_handle = 0;
        fp->_fdflags = 0;
        fp->_fcntl = 0;
        fp->_amode = 0;
        __fd_lock();
        r = pass_fd(file, from, next);
        __fd_unlock();
        if (fp->_flags == 1)
          release_raw_file(fp);
        return r;
      }
    }
  if (file >= 0 && file <= 2)
    return 0;
  errno = ENOENT;
  return -1;
}

int _close(int file)
{
  return __close_fd(file, -1, NULL);
}
