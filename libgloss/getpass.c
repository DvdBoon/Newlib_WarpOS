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
#include <exec/types.h>
#include <dos/dos.h>
#include <proto/dos.h>
#pragma pack(pop)

#include <string.h>
#include <errno.h>
#include <pwd.h>

char *getpass(const char *prompt)
{
  static char pwdbuf[_PASSWORD_LEN];
  BPTR in,out;
  int cons=0,len=0;

  if (in = Open("CONSOLE:",MODE_OLDFILE)) {
    out = in;
    cons = 1;
  }
  else {
    in = Input();
    out = Output();
  }
  pwdbuf[0] = '\0';

  if (SetMode(in,DOSTRUE)) {
    Write(out,prompt,strlen(prompt));

    for (;;) {
      if (WaitForChar(in,TICKS_PER_SECOND/2)) {
        char c;

        Read(in,&c,1);
        if (c == '\003') {
          Write(out,"\r\n",2);
          Write(out,prompt,strlen(prompt));
          len = 0;
        }
        else if (c=='\b' || c==127) {
          if (len > 0)
            len--;
        }
        else if (c=='\r' || c=='\n') {
          Write(out,"\r\n",2);
          break;
        }
        else if (len < _PASSWORD_LEN) {
          pwdbuf[len++] = c;
        }
        pwdbuf[len] = '\0';
      }
    }

    CheckSignal(SIGBREAKF_CTRL_C);
    SetMode(in,DOSFALSE);
    if (cons)
      Close(in);
    return pwdbuf;
  }

  /* TWO DEFECTS ON THIS PATH, and the leak is the worse one.  When
     Open("CONSOLE:") succeeded above, cons is 1 and in holds an open file
     handle -- but the Close(in) is inside the success branch, so every
     getpass() that got a console and then failed SetMode() leaked that
     handle for the life of the program.
     And SUSv2 requires errno set when getpass() returns a null pointer.
     ENOTTY ("Not a character device", sys/errno.h:57) is what the condition
     is: SetMode(in, DOSTRUE) is the call that puts a console into raw mode,
     and it fails when the handle is not an interactive console.
     NOT __seterrno(): whether SetMode() sets IoErr() on failure is something
     I could not check, and __seterrno() answers an unset IoErr() with EPERM
     rather than leaving errno alone -- its loop walks _errortable to the
     "0, EPERM" terminator (open.c, __seterrno) -- so it would quietly report
     "operation not permitted" for a non-console. */
  errno = ENOTTY;
  if (cons)
    Close(in);

  return NULL;
}
