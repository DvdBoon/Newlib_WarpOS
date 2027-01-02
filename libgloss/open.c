/*
 * POSIX Compatibility Library for AmigaOS
 *
 * Written by Frank Wille <frank@phoenix.owl.de> in 2003-2006
 *
 * $Id$
 *
 * Adapted for NewLib3 by Dennis van der Boon in 2019
 */

#define __LINUX_ERRNO_EXTENSIONS__

#pragma pack(push,2)
#include <dos/dosextens.h>
#include <proto/dos.h>
#pragma pack(pop)

#include <stdarg.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include <fcntl.h>
#include <sys/stat.h>
#include "prot.h"
#include "fdflags.h"
#include <stdio.h>
#include <errno.h>

#include "amigapath.h"
extern int * __fp;
extern int __maxfd;

FILE * __sfp (struct _reent *d);

/* Table to convert amigados error messages to unix ones */

static long _errortable[] = {
  ERROR_NO_FREE_STORE		,ENOMEM,
  ERROR_TASK_TABLE_FULL		,EPROCLIM,
/*ERROR_BAD_TEMPLATE
  ERROR_BAD_NUMBER
  ERROR_REQUIRED_ARG_MISSING
  ERROR_KEY_NEEDS_ARG*/
  ERROR_TOO_MANY_ARGS		,E2BIG,
/*ERROR_UNMATCHED_QUOTES*/
  ERROR_LINE_TOO_LONG		,E2BIG,
/*ERROR_FILE_NOT_OBJECT
  ERROR_INVALID_RESIDENT_LIBRARY
  ERROR_NO_DEFAULT_DIR*/
  ERROR_OBJECT_IN_USE		,ETXTBSY,
  ERROR_OBJECT_EXISTS		,EEXIST,
  ERROR_DIR_NOT_FOUND		,ENOENT,
  ERROR_OBJECT_NOT_FOUND	,ENOENT,
  ERROR_BAD_STREAM_NAME		,ENAMETOOLONG,
  ERROR_OBJECT_TOO_LARGE	,EFBIG,
  ERROR_ACTION_NOT_KNOWN	,ENODEV,
/*ERROR_INVALID_COMPONENT_NAME
  ERROR_INVALID_LOCK
  ERROR_OBJECT_WRONG_TYPE*/
  ERROR_DISK_NOT_VALIDATED	,EBUSY,
  ERROR_DISK_WRITE_PROTECTED	,EROFS,
  ERROR_RENAME_ACROSS_DEVICES	,EXDEV,
  ERROR_DIRECTORY_NOT_EMPTY	,ENOTEMPTY,
  ERROR_TOO_MANY_LEVELS		,ENAMETOOLONG,
  ERROR_DEVICE_NOT_MOUNTED	,ENXIO,
  ERROR_SEEK_ERROR		,ESPIPE,
/*ERROR_COMMENT_TOO_BIG*/
  ERROR_DISK_FULL		,ENOSPC,
  ERROR_DELETE_PROTECTED	,EACCES,
  ERROR_WRITE_PROTECTED		,EACCES,
  ERROR_READ_PROTECTED		,EACCES,
  ERROR_NOT_A_DOS_DISK		,EFTYPE,
  ERROR_NO_DISK			,ENXIO,
/*ERROR_NO_MORE_ENTRIES
  ERROR_IS_SOFT_LINK
  ERROR_OBJECT_LINKED*/
  ERROR_BAD_HUNK		,ENOEXEC,
/*ERROR_NOT_IMPLEMENTED
  ERROR_RECORD_NOT_LOCKED
  ERROR_LOCK_COLLISION
  ERROR_LOCK_TIMEOUT
  ERROR_UNLOCK_ERROR
  ERROR_BUFFER_OVERFLOW
  ERROR_BREAK*/
  ERROR_NOT_EXECUTABLE		,EACCES,
  0				,EPERM
};
  
void __seterrno_from(long amigaerror)
{ long *ptr=_errortable,err;

  while((err=*ptr++)&&(err!=amigaerror))
    ++ptr;
  errno=*ptr;
}

void __seterrno(void)
{
  __seterrno_from(IoErr());
}

/* The lowest free number from fd up.  The caller holds __fd_lock().  */
int getfd_from (int fd)
{
while(fd < __maxfd)
  {
  if (!__fp[fd])
	break;
  ++fd;
  }

  while (fd >= __maxfd)
    {
    int n = __maxfd + __maxfd + 8;
    int *grown = calloc(n, sizeof(int));
    if (!grown)
      {
	errno = ENOMEM;
	return -1;
      }

    /* read() and others look in the table without the lock.  So the old one
       stays in memory, and the new one is in place before its size is.  */
    memcpy(grown, __fp, __maxfd * sizeof(int));
    *(int *volatile *)&__fp = grown;
    *(volatile int *)&__maxfd = n;
    }
return fd;
}

int getfd (void)
{
return getfd_from(0);
}

/* Give fp the lowest free number from FROM up.  */
int __take_fd (FILE *fp, int from)
{
  __fd_lock();
  int fd = getfd_from(from);
  if (fd >= 0)
    __fp[fd] = (int)fp;
  __fd_unlock();
  return fd;
}

/* The same for a copy of fd.  */
int __dup_fd (int fd, int from)
{
  FILE *fp;
  int newfd = -1;

  __fd_lock();
  if (fd < 0 || fd >= __maxfd || !(fp = (FILE *)__fp[fd]))
    errno = EBADF;
  else if ((newfd = getfd_from(from)) >= 0) {
    __fp[newfd] = (int)fp;
    fp->_nestcnt++;
  }
  __fd_unlock();
  return newfd;
}

static int open_file (const char *, int, mode_t, FILE *);

int _open_fp (const char *origname, int flags, mode_t mode, FILE *fp)
{  
  int fd;
  errno = 0;

  if (origname == NULL) {
    errno = EFAULT;
    return -1;
  }

  /* POSIX: an empty pathname fails with ENOENT.  Without this test Lock()
     below returns a lock on the CURRENT DIRECTORY for "" -- measured, not
     reasoned: Lock("") gave 0x0235f1e1 with IoErr 0 and fib_DirEntryType 2,
     while Lock(".") gave 0 with ERROR_OBJECT_NOT_FOUND.  So fopen("")
     SUCCEEDED and an empty filename looked openable, which broke
     package.searchpath(): loadlib.c:429's readable("") returned true, the
     empty template that attrib.lua:27 appends was reported as a found file,
     and attrib.lua:33's "assert(not s and ...)" failed.
     Four over-long-path guards already exist (link.c:37, mkdir.c:39,
     rename.c:33 and :44); there was no empty-path guard anywhere in
     libgloss. */
  if (*origname == '\0') {
    errno = ENOENT;
    return -1;
  }

  if ((flags & O_ACCMODE) == O_ACCMODE) {
    /* only O_RDONLY, O_WRONLY or O_RDWR allowed! */
    errno = EINVAL;
    return -1;
  }
  /* fopen() and freopen() give their own FILE back when this fails.  */
  int raw = !fp;
  if (raw && !(fp = __sfp(_REENT)))
    return -1;
  /* Take the number first: while this thread waits for DOS another one can
     open a file.  */
  fp->_fdflags |= FDFL_OPENING;
  fd = __take_fd(fp, 0);
  if (fd >= 0 && open_file(origname, flags, mode, fp) < 0) {
    __fd_lock();
    __fp[fd] = 0;
    __fd_unlock();
    fd = -1;
  }
  fp->_fdflags &= ~FDFL_OPENING;
  if (fd < 0 && raw)
    release_raw_file(fp);
  return fd;
}

/* Opens the file for fp, which has its number already.  Returns 0 or -1.  */
static int open_file (const char *origname, int flags, mode_t mode, FILE *fp)
{
  struct FileInfoBlock fib;  /* longword-aligned! */
  BPTR fh=0,lock;
  int existed = 0;              /* Lock() below proved the file is there */
  STRPTR name = (STRPTR)__amigapath(origname);

  flags &= O_ACCMODE|O_NONBLOCK|O_APPEND|O_CREAT|O_TRUNC|O_EXCL;
  fp->_fcntl = flags;

  if (lock = Lock(name,SHARED_LOCK)) {
    existed = 1;      /* whatever happens below, the file IS there */
    if (Examine(lock,&fib)) {
      if (fib.fib_DirEntryType >= 0) {
        /* it's a directory! special handling! */
        if (flags & (O_CREAT|O_TRUNC|O_APPEND|O_RDWR|O_WRONLY)) {
          errno = EISDIR;
          UnLock(lock);
          return -1;
        }
	fp->_handle = lock;
	fp->_fdflags |= FDFL_DIRLOCK;
        return 0;
      }
      else if (flags & (O_WRONLY|O_RDWR|O_TRUNC|O_APPEND)) {
        /* POSIX requires an open for writing to fail when write permission
           is denied.  On AmigaOS the owner bits are inverted: FIBF_WRITE
           set means write is NOT allowed.  Examine() above already filled
           fib, so this needs no extra DOS call.  Without this check the
           open succeeds and only the later write fails with EACCES. */
        if (fib.fib_Protection & FIBF_WRITE) {
          UnLock(lock);
          errno = EACCES;
          return -1;
        }
      }
    }
    if (!(fh = OpenFromLock(lock)))
      UnLock(lock);
  }
  else if (IoErr() == ERROR_ACTION_NOT_KNOWN) {
    /* handler doesn't support Lock(), so it's not a directory - try Open() */
    fh = Open(name,MODE_OLDFILE);
  }

  if (flags & O_CREAT) {
    if ((flags& O_EXCL) && fh!=0) {   /* file already exists? */
      errno = EEXIST;
      Close(fh);
      return -1;
    }
    if (fh == 0 && existed) {
      /* THE FILE EXISTS -- Lock() above succeeded on it -- and OpenFromLock()
         is what failed.  fh == 0 here does NOT mean "absent", and falling
         into the MODE_NEWFILE path below would TRUNCATE a file we were only
         asked to append to.  Open(MODE_NEWFILE) deletes the contents, and
         the line after it even clears O_APPEND, "don't need those on a fresh
         file" -- so the data is gone before a byte is written.

         SCOPE, HONESTLY: this branch has never been seen to run.  It was
         written while chasing Lua 5.5.1's files.lua:123, where io.open(f,
         "ab") landed on a 0-byte file, and the theory was that OpenFromLock()
         had failed here.  It had not: rename.c was deleting the file at
         files.lua:121 (see the comment there), so by the time this code ran
         the file really was absent, Lock() had failed and `existed` was 0.
         The real defect was in rename.c and is fixed there.

         The change is kept because the reasoning stands on its own: an
         OpenFromLock() failure is not evidence of absence, and answering it
         by truncating is wrong whatever made it fail.  Treat it as a guard,
         not as a fix for an observed symptom, and do not cite hardware
         evidence for it -- there is none. */
      if (!(fh = Open(name,MODE_OLDFILE))) {
        __seterrno();
        return -1;
      }
    }
    else if (fh == 0) {
      /* we have to create the file */
      if (fh = Open(name,MODE_NEWFILE)) {
        /* The mode is applied in close.c via NameFromFH + SetProtection,
           not here - see the comment below. */
        Close(fh);
        fh = Open(name,MODE_OLDFILE);
        /* The protection mode has to be set when the file is closed,
           otherwise we might not be able to write to it any longer. */ 
        /* The caller's mode, with the umask applied here because POSIX
           applies it at creation time.  close.c reads it back. */
        fp->_amode = (int) __get_masked_prot(mode);
        fp->_fdflags |= FDFL_MODESET;   
      }
      if (fh == 0) {
        __seterrno();
        return -1;
      }
      flags &= ~(O_TRUNC|O_APPEND);  /* don't need those on a fresh file */
    }
  }
  else if (fh == 0) {
    /* No handle, and we were not asked to create anything -- but that is not
       proof the name cannot be OPENED, so try Open() before giving up.

       TWO things reach here with fh == 0, and it matters that it is two:
         - Lock() failed with anything other than ERROR_ACTION_NOT_KNOWN,
           which is the only error the retry at :201 answers;
         - Lock() SUCCEEDED and OpenFromLock() failed at :198, which sets
           fh = 0 and unlocks.
       An ordinary Open() is the right answer to both.

       MEASURED: with /dev/null mapped to NIL: (__stdiowin.c:46-71),
       fopen("/dev/null","w") and ("a") worked -- O_CREAT sends those down the
       MODE_NEWFILE path above -- while fopen("/dev/null","r"), which carries
       no O_CREAT, came back NULL from right here.  Adding the Open() below
       made it return a handle that reads 0 bytes with feof set, which is what
       POSIX asks of /dev/null.  (devnulltest D4, hardware, 5 Dec 2026.)

       WHICH route NIL: takes IS NOW MEASURED -- tests/nilprobe.c on hardware,
       5 Dec 2026, raw DOS calls with nothing from libgloss in between:

         NIL:          Lock = 0, IoErr 218 ERROR_DEVICE_NOT_MOUNTED
                       Open(MODE_OLDFILE) = a handle
         absent file   Lock = 0, IoErr 205 ERROR_OBJECT_NOT_FOUND
                       Open(MODE_OLDFILE) = 0, IoErr 205
         ordinary file Lock = a lock, OpenFromLock = a handle
         directory     Lock = a lock, OpenFromLock = 0,
                       IoErr 212 ERROR_OBJECT_WRONG_TYPE

       So it is the FIRST route, and ERROR_ACTION_NOT_KNOWN is 209: the retry
       at :201 could never have fired for NIL: whatever it did.  Note that
       Lock() reports a DOS DEVICE as "not mounted", so keying this on a list
       of device errors would be guesswork -- trying Open() answers it without
       needing to know which error a given handler picks.

       The absent-file row is the one that matters for the cost of this
       branch: one extra DOS call, and the SAME errno, because 205 is
       ERROR_OBJECT_NOT_FOUND which _errortable maps to ENOENT at :52.

       One behaviour change worth knowing, from the directory row.  A
       directory normally returns above as an FDFL_DIRLOCK fd at :173-184 and
       never reaches here; it only arrives if Examine() failed on its lock.
       In that case errno is now EPERM rather than ENOENT, because
       ERROR_OBJECT_WRONG_TYPE is one of the three errors left commented out
       of _errortable at :56-58, so __seterrno() falls through to its
       terminator `0, EPERM` at :85.  POSIX would want EISDIR; neither value
       is that, and this is not the branch to fix it in.

       __seterrno() replaces an unconditional errno = ENOENT that used to sit
       here, which reported "no such file" for every one of the cases above,
       a write-protected or in-use object included. */
    if (!(fh = Open(name,MODE_OLDFILE))) {
      __seterrno();
      return -1;
    }
  }

  if (flags & O_TRUNC) {
    LONG rc = SetFileSize(fh,0,OFFSET_BEGINNING);

    if (IoErr() == ERROR_ACTION_NOT_KNOWN) {
      /* fallback to NEWFILE-method, which might destroy protection flags */
      Close(fh);
      if (fh = Open(name,MODE_NEWFILE)) {
        Close(fh);
        fh = Open(name,MODE_OLDFILE);
      }
      rc = fh ? 0 : -1;
    }
    if (rc == -1) {
      if (fh)
        Close(fh);
      errno = EIO; /* @@@ truncating failed */
      return -1;
    }
    flags &= ~O_APPEND;  /* doesn't make sense on truncated files */
  }

  if (flags & O_APPEND) {
    if (Seek(fh,0,OFFSET_END) == -1) {
      errno = EIO; /* @@@ seek failed */
      Close(fh);
      return -1;
    }
  }

  if (IsInteractive(fh))
    fp->_fdflags |= FDFL_INTERACTIVE;
  else if ((existed || (fp->_fdflags & FDFL_MODESET))
           && ((struct FileHandle *)BADDR(fh))->fh_Type)
    fp->_fdflags |= FDFL_FILE;	/* not a device, nor NIL: */
  fp->_handle = fh;
  return 0;
}

int open(const char *origname, int flags, ...)
{
  FILE * fp = NULL;
  mode_t mode;
  va_list vl;
  va_start(vl,flags);
  mode = va_arg(vl,mode_t);
  va_end(vl);

  return _open_fp(origname, flags, mode, fp);
}
