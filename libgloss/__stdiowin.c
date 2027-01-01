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
#include <stdlib.h>
#include <string.h>
#include <unistd.h>
#include <sys/types.h>
#include <sys/stat.h>
#include <fcntl.h>
#include "fdflags.h"

#pragma pack(push,2)
#include <exec/memory.h>
#include <dos/dos.h>
#include <proto/exec.h>
#include <proto/dos.h>
#include <powerpc/powerpc_protos.h>
#pragma pack(pop)

extern void __call_exitprocs (int code, void *d);
extern void __sinit (struct _reent *);
static int __pathconv;

int __maxfd;
int * __fp;

int __stdin;
int __stdout;
int __stderr;

/* Un*x style names for AmigaDOS; the callers use the macro in amigapath.h.

   "." and ".." as whole parts of a name mean nothing to AmigaDOS.  Its drawer
   above is an empty part: "../x" is "/x" and "dir/../x" is "dir//x".  These
   are always converted.

   With NOIXPATHS=1 "/volume/x" becomes "volume:x" and "//" becomes "/".  Not
   without it: "/x" and "dir//x" are good AmigaDOS names, see above.

   "/dev/null" is NIL: in any case, which this port opens directly.  There is
   nothing like /dev/full and /dev/zero in AmigaDOS, so they stay unknown.  */

/* The length of "." or ".." if s begins with one as a whole part, or 0.  */
static int dots(const char *s)
{
  int n = s[0]!='.' ? 0 : s[1]!='.' ? 1 : 2;
  return s[n]=='/' || s[n]=='\0' ? n : 0;
}


/* The room for the new name, or 0 if DOS can have path as it is.  */
size_t __amigapath_size(const char *path)
{
  const char *s;
  int start = 1, change;

  if (path==NULL)
    {
    errno = EFAULT;
    return 0;
    }
  change = strcmp(path,"/dev/null")==0 || (__pathconv && *path=='/');
  for (s = path; *s; s++)
    {
    if ((start && dots(s)) || (__pathconv && s[0]=='/' && s[1]=='/'))
      change = 1;
    start = *s=='/' || *s==':';
    }
  /* It never gets longer, apart from "SYS:" for "/".  */
  return change ? s-path+sizeof("SYS:") : 0;
}


char *__amigapath_to(char *name, const char *path)
{
  char *d = name;
  int n, start = 1;

  if (strcmp(path,"/dev/null")==0)
    return strcpy(name,"NIL:");

  if (__pathconv && *path=='/')
    {
    do  /* the drawer above the root is the root */
      path += dots(path+1)+1;
    while (*path=='/');
    if (*path=='\0')
      return strcpy(name,"SYS:");
    while (*path!='/' && *path!='\0')
      *d++ = *path++;
    *d++ = ':';
    while (*path=='/')
      path++;
    }

  while (*path)
    {
    if (start && (n = dots(path)))
      {
      if (n==2)
        *d++ = '/';
      path += n;
      while (*path=='/')  /* ".//x" is not "/x" */
        path++;
      }
    else
      {
      start = *path=='/' || *path==':';
      *d++ = *path++;
      if (__pathconv && path[-1]=='/')
        while (*path=='/')
          path++;
      }
    }
  *d = '\0';
  return name;
}


void doexit (void)
{
  int code = 0;
    __call_exitprocs (code, NULL);
  if (_GLOBAL_REENT->__cleanup)
    (*_GLOBAL_REENT->__cleanup) (_GLOBAL_REENT);
  return;
}


void __initamigapath(void)
{
  char *s;
  s=getenv("NOIXPATHS"); /* Check explicitly for "1", so we can override it locally */
  __pathconv = s&&s[0]=='1'&&s[1]=='\0'; /* with 'set NOIXPATHS 0' */
}

void __init_fd()
{
  __maxfd = 256;
  __fp = (int *)calloc(1, __maxfd * sizeof(int));
  if (!__fp)
    {
    errno = ENOMEM;
    exit(ENOMEM);
    }
  __stdin = Input();
  __stdout = Output();
  __stderr = __stdout;

  /* This fills __fp[0], [1] and [2].  stdio did it on its first use, so
     write (1, ...) before that failed with EBADF.  */
  __sinit (_GLOBAL_REENT);
}


void __exit_fd()
{
  for (int i = 0; i < __maxfd; ++i)
    {
    if (__fp[i])
      close(i);
    }
}


int __mystat(struct stat *buf,struct FileInfoBlock *fib)
{
   buf->st_dev=0;
   buf->st_ino=fib->fib_DiskKey;
   buf->st_mode=
     (fib->fib_DirEntryType<0?S_IFREG:
        (fib->fib_DirEntryType!=ST_SOFTLINK?S_IFDIR:S_IFLNK))|
     (fib->fib_Protection&FIBF_READ?0:S_IRUSR)|
     (fib->fib_Protection&FIBF_WRITE?0:S_IWUSR)|
     (fib->fib_Protection&FIBF_EXECUTE?0:S_IXUSR)|
     (fib->fib_Protection&FIBF_GRP_READ?S_IRGRP:0)|
     (fib->fib_Protection&FIBF_GRP_WRITE?S_IWGRP:0)|
     (fib->fib_Protection&FIBF_GRP_EXECUTE?S_IXGRP:0)|
     (fib->fib_Protection&FIBF_OTR_READ?S_IROTH:0)|
     (fib->fib_Protection&FIBF_OTR_WRITE?S_IWOTH:0)|
     (fib->fib_Protection&FIBF_OTR_EXECUTE?S_IXOTH:0);
   buf->st_nlink=0;
   buf->st_uid=fib->fib_OwnerUID;
   buf->st_gid=fib->fib_OwnerGID;
   buf->st_rdev=0;
   buf->st_size=fib->fib_Size;
   buf->st_atime=buf->st_mtime=buf->st_ctime=
    ((fib->fib_Date.ds_Days+2922)*1440+fib->fib_Date.ds_Minute)*60+
     fib->fib_Date.ds_Tick/TICKS_PER_SECOND;
   buf->st_atim.tv_nsec=buf->st_mtim.tv_nsec=buf->st_ctim.tv_nsec=0;
   /* The buffer stdio makes for a file: few, large calls of the 68k side. */
   buf->st_blksize=S_ISREG(buf->st_mode) ? 16384 : 512;
   buf->st_blocks=fib->fib_NumBlocks;
   return 0;
}

/* Replace this with your own if you want */

// char __stdiowin[]="CON://///AUTO/CLOSE/WAIT";
char __stdiowin[]="NIL:";

/* Add these three functions to the lists */

  static void *const __hunkctor_init_initamigapath[2]
  __attribute__((section(".init"), used)) = { (void *) __initamigapath, (void *) 160 };
  static void *const __hunkctor_fini_doexit[2]
  __attribute__((section(".fini"), used)) = { (void *) doexit, (void *) 210 };
  static void *const __hunkctor_init_init_fd[2]
  __attribute__((section(".init"), used)) = { (void *) __init_fd, (void *) 130 };
  static void *const __hunkctor_fini_exit_fd[2]
  __attribute__((section(".fini"), used)) = { (void *) __exit_fd, (void *) 130 };
