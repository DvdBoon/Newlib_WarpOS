/*
 * $Id$
 *
 * Adapted for NewLib3 by Dennis van der Boon in 2019
 */

#include <stdlib.h>

#pragma pack(push,2)
#include <exec/memory.h>
#include <dos/dos.h>
#include <dos/dosextens.h>   /* struct Process, for pr_WindowPtr below */
#include <proto/exec.h>
#include <proto/dos.h>
#include <powerpc/powerpc_protos.h>
#include <workbench/startup.h>
extern struct WBStartup *_WBenchMsg;
#pragma pack(pop)

extern char __stdiowin[];

extern int    __argc; /* Defined in startup */
extern char **__argv;
extern char  *__commandline;
extern unsigned long __commandlen;

static char *cline=NULL; /* Copy of commandline */
static BPTR cd=0l;       /* Lock for Current Directory */
static BPTR window=0l;   /* CLI-window for start from workbench */

/* This guarantees that this module gets linked in.
   If you replace this by an own reference called
   __nocommandline you get no commandline arguments */
void __nocommandline (void) __attribute__((alias("__initcommandline")));

void __initcommandline(void)
{
  struct WBStartup *wbs=_WBenchMsg;

  /* NO DOS REQUESTERS, for the whole process, set once here.
     A by-name dos.library call -- Lock, Open, GetVar and the rest -- puts up
     "Please insert volume X in any drive" when it cannot reach the volume.
     That is wrong for a POSIX library, whose contract is to return -1 and set
     errno; a C program calling stat() must not block on a GUI requester.
     Measured by him, 5 Dec 2026: "setenv PATH x" then a getenv("PATH") gave
     "Please insert volume a in any drive", because newlib/stdlib/getenv_r.c:137
     calls GetVar bare.

     stat.c:26/:34/:36, readlink.c:26 and execve.c:79-81 already do this
     per call, and stat.c:34's own comment is "avoid possible dos-requesters
     ;-(".  A repo-wide grep for pr_WindowPtr finds ONLY those three, against
     ~20 other files with unsuppressed by-name calls (D:\tmp\reqaudit.py).
     Doing it once at init covers all of them and has no return path between a
     save and a restore to get wrong, which is where the per-call form leaks.

     -1 means "never ask, just fail".  The three per-call sites still save and
     restore around their own calls, which is harmless and idempotent.
     TO REVERT: delete this block.  An application that wants requesters can
     set pr_WindowPtr itself after startup. */
  {
    struct Process *me = (struct Process *)FindTask(NULL);

    if (me != NULL && me->pr_Task.tc_Node.ln_Type == NT_PROCESS)
      me->pr_WindowPtr = (APTR)-1;
  }

  if (wbs!=NULL)
    {
    if (__stdiowin[0])
      {
      BPTR win;

      if((window=win=Open(__stdiowin,MODE_OLDFILE))==0l)
        exit(RETURN_FAIL);
      SelectInput(win);
      SelectOutput(win);
      }
    if(wbs->sm_ArgList!=NULL) /* cd to icon */
      cd=CurrentDir(DupLock(wbs->sm_ArgList->wa_Lock));

    __argc=0;
    __argv=(char **)wbs;
    }
  else
    { 
    char **av,*a,*cl=__commandline;
    size_t i=__commandlen;
    int ac;

    if (!(cline=(char *)AllocVecPPC(i+1,MEMF_ANY,32L))) /* get buffer */
      exit(RETURN_FAIL);
  
    for (a=cline,ac=1;;) /* and parse commandline */
      {
      while(i&&(*cl==' '||*cl=='\t'||*cl=='\n'))
        {
        cl++;
        i--;
        }
      if (!i)
        break;
      if (*cl=='\"')
        {
        cl++;
        i--;
        while(i)
          {
          if (*cl=='\"')
            {
            cl++;
            i--;
            break;
            }
          if (*cl=='*')
            {
            cl++;
            i--;
            if (!i)
              break;
            }
          *a++=*cl++;
          i--;
          }
        }
      else
        while(i&&(*cl!=' '&&*cl!='\t'&&*cl!='\n'))
          {
          *a++=*cl++;
          i--;
          }
      *a++='\0';
      ac++;
      }
      /* NULL Terminated */
    if (!(__argv=av=(char **)AllocVecPPC(((__argc=ac)+1)*sizeof(char *),MEMF_ANY|MEMF_CLEAR,32L)))
      exit(RETURN_FAIL);

    for (a=cline,i=1;i<ac;i++)
      { 
      av[i]=a;
      while(*a++); 
      }
  
    for (i=256;;i+=256) /* try in steps of 256 bytes */
      {
      if(!(*av=(char *)AllocVecPPC(i,MEMF_ANY,32L)))
        break;
      GetProgramName(*av,i); /* Who am I ? */
      if (IoErr()!=ERROR_LINE_TOO_LONG)
        break;
      FreeVecPPC(*av);
      }
  
    if (*av==NULL)
      exit(RETURN_FAIL);
    }
}


void __exitcommandline(void)
{
  struct WBStartup *wbs=_WBenchMsg;

  if (wbs!=NULL)
    {
    BPTR file;
    if ((file=window)!=0l)
      Close(file);
    if (wbs->sm_ArgList!=NULL) /* set original lock */
      UnLock(CurrentDir(cd));
    }
  else
    {
    char *cl=cline;

    if (cl!=NULL)
      {
      char **av=__argv;

      if (av!=NULL)
        { 
        if(*av!=NULL)
          FreeVecPPC(*av);
        FreeVecPPC(av);
        }
      FreeVecPPC(cl);
      }
    }
}

  static void *const __hunkctor_init_initcommandline[2]
  __attribute__((section(".init"), used)) = { (void *) __initcommandline, (void *) 150 };
  static void *const __hunkctor_fini_exitcommandline[2]
  __attribute__((section(".fini"), used)) = { (void *) __exitcommandline, (void *) 150 };
