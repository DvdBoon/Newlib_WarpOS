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
#include <string.h>
#include <errno.h>
#include "fdflags.h"

#include "amigapath.h"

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

    /* Only the program is a name.  The rest belongs to that program.  */
    size_t len = strcspn(command," \t\n");
    char *word = __builtin_alloca(len+1);
    char *prog, *cmd;

    memcpy(word,command,len);
    word[len] = '\0';
    prog = __amigapath(word);
    cmd = __builtin_alloca(strlen(prog)+strlen(command+len)+1);
    strcpy(cmd,prog);
    strcat(cmd,command+len);

    {
      switch (SystemTags((STRPTR)cmd,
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
