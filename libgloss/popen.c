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
#include <dos/dos.h>
#include <dos/dostags.h>
#include <proto/dos.h>
#include <proto/exec.h>
#pragma pack(pop)

#include <stdio.h>
#include <errno.h>
#include "fdflags.h"

extern char *__amigapath(const char *path);

FILE *popen(const char *command,const char *mode)
{
  char pipename[32];
  static ULONG last = 0;
  ULONG id;
  FILE *fp = 0;
  BPTR pipe=0, null=0;

  if (mode[1]!='\0' || (*mode!='r' && *mode!='w')) {
    errno = EINVAL;
    return NULL;
  }

  id = (ULONG)FindTask(NULL);
  __fd_lock();
  if (last)
    id = last + 1;
  last = id;
  __fd_unlock();

  /* this requires a working queue-handler! */
  sprintf(pipename,"PIPE:warpos_popen_%08lx",id);
  errno = 0;
  if ((pipe = Open(pipename,MODE_NEWFILE))!=0 &&
      (null = Open("NIL:",MODE_NEWFILE))!=0) {

    STRPTR cmd = (STRPTR)__amigapath(command);

    /* The conversion used to be an argument to SystemTags(), so a NULL from
       __amigapath()'s strdup failure (__stdiowin.c:52-57, which sets ENOMEM)
       was handed to it as the command string.  Hoisted so it can be tested.
       On NULL the switch is skipped, fp stays 0, ENOMEM stands, and the
       cleanup below still closes both handles. */
    if (cmd != NULL) {
      switch (SystemTags(cmd,
                         SYS_Input,*mode=='r'?null:pipe,
                         SYS_Output,*mode=='r'?pipe:null,
                         SYS_Asynch,TRUE,
                         SYS_UserShell,TRUE,
                         TAG_END)) {
        case 0:
          fp = fopen(pipename,mode);
          pipe = null = 0;
          break;
        case -1:
          errno = ENOMEM;
          break;
        default:
          errno = EIO;
          break;
      }
    }
  }
  else
    errno = EIO;

  if (null)
    Close(null);
  if (pipe)
    Close(pipe);

  return fp;
}
