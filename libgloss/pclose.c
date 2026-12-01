/*
 * POSIX Compatibility Library for AmigaOS
 *
 * Written by Frank Wille <frank@phoenix.owl.de> in 2005
 *
 * $Id$
 *
 * Adapted for NewLib3 by Dennis van der Boon in 2019
 */

#include <stdio.h>
#include <errno.h>


int pclose(FILE *fp)
{
  if (fp == NULL) {
    /* It used to return -1 here with no errno at all. */
    errno = EBADF;
    return -1;
  }

  /* THE EXIT CODE STILL CANNOT BE RETURNED, and the reason is in popen.c
     rather than here: popen.c:49 launches the command with SYS_Asynch, TRUE,
     so SystemTags() returns as soon as the process starts and popen keeps
     NOTHING that identifies it -- no process pointer, no handle, no
     completion signal.  There is nothing for pclose to wait on.  Giving it
     one means changing popen() to keep a handle (CreateNewProc with
     NP_ExitCode, or a signal on exit), which is a redesign of popen and not a
     change to pclose, so it is left undone deliberately rather than marked
     @@@.  A caller that needs the exit status cannot get it from this port.

     What IS fixed: fclose()'s result was discarded, so pclose() reported
     success for a stream that failed to flush or close.  POSIX requires -1 on
     error, and fclose() has already set errno. */
  if (fclose(fp) != 0)
    return -1;

  return 0;
}
