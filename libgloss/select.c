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
#include <proto/dos.h>
#include <powerpc/powerpc_protos.h>
#include <devices/timer.h>
#pragma pack(pop)

#include <sys/types.h>
#include <sys/time.h>
#include <string.h>
#include <unistd.h>
#include <fcntl.h>
#include <errno.h>
#include <stdio.h>
#include "fdflags.h"

/* from bsdsocket.c, we don't want to include bsdsocket.h */
extern int __socket_select(int,fd_set *,fd_set *,fd_set *,
                           struct timeval *,unsigned long *);

/* Wait for this number of microseconds, when polling.
   timer.device might have problems with 0. */
#define POLLING_MICROS 10

/* Microseconds to wait on each file, when there is an infinite timeout. */
#define WAIT_MICROS 1000

/* Longest single WaitTime() chunk.  tv_sec is an UNSIGNED 32-bit field here
   (devices/timer.h:31-34 "ULONG tv_secs", reached through sys/_timeval.h:61-63),
   so tv_sec * 1000000 wraps above 4294 seconds.  Both timed waits below already
   clamped to 1000 seconds expressed in microseconds, as a bare 1000000000 in
   two places; nanosleep.c:23 chunks at the same 1000 seconds. */
#define MAX_WAIT_SECS   1000
#define MAX_WAIT_MICROS 1000000000

extern int __maxfd;
extern int * __fp;

static void amitcp2fd(fd_set *dst,fd_set *src,int nfds)
/* convert AmiTCP socket descriptors to PosixLib descriptors */
{
  FILE * fp;
  int i,j;

  if (dst) {
    for (i=0; i<nfds; i++) {
      if (FD_ISSET(i,src)) {
        for (j=0; j<__maxfd; j++) {
          if (fp = (FILE *) __fp[j]) {
            if (fp->_fdflags & FDFL_SOCKET) {
              if (i == fp->_handle) {
                FD_SET(j,dst);
                break;
              }
            }
          }
        }
      }
    }
  }
}


static int poll_interactive(fd_set *dst,fd_set *src,int nfds,ULONG timeout)
/* poll all blocking, interactive files with a timeout on each */
{
  FILE * fp;
  int i,n;

  if (timeout < POLLING_MICROS)
    timeout = POLLING_MICROS;
  for (i=0,n=0; i<nfds; i++) {
    if (FD_ISSET(i,src)) {
      if (fp = (FILE *)__fp[i]) {
        if (WaitForChar(fp->_handle,timeout)) {
          if (!(FD_ISSET(i,dst))) {
            FD_SET(i,dst);
            n++;
          }  
        }
      }
    }
  }
  return n;
}


int select(int nfds, fd_set *readfds, fd_set *writefds,
           fd_set *exceptfds, struct timeval *timeout)
{
  int nsock=0,nblock=0,nfile=0,tcp_nfds=0;
  fd_set tcpread,tcpwrite,tcpexcept,blockfds;
  struct timeval polltv;
  FILE * fp;
  int i,n;

  if (nfds > FD_SETSIZE)
    nfds = FD_SETSIZE;
  if (nfds > __maxfd)
    nfds = __maxfd;

  if (timeout) {
    /* tv_sec and tv_usec are both UNSIGNED here: sys/_timeval.h:62-63 maps
       these names onto the AmigaOS struct's tv_secs/tv_micro.  The old test
       was "tv_sec < 0 || tv_usec < 0", which -Wtype-limits reported as always
       false.  POSIX requires tv_usec in [0,1000000), and a negative value
       handed in arrives as a large unsigned, so the range test catches what
       the sign test was reaching for.  tv_sec is deliberately NOT rejected:
       :232 clamps a large one rather than failing, and so does :277 now. */
    if (timeout->tv_usec >= 1000000) {
      errno = EINVAL;
      return -1;
    }
  }
  polltv.tv_sec = 0;
  polltv.tv_usec = POLLING_MICROS;

  FD_ZERO(&tcpread);
  FD_ZERO(&tcpwrite);
  FD_ZERO(&tcpexcept);
  FD_ZERO(&blockfds);
  errno = EBADF;

  if (readfds) {
    /* scan read-fd_set for blocking-, non-blocking files and sockets */

    for (i=0; i<nfds; i++) {
      if (FD_ISSET(i,readfds)) {
         FD_CLR(i,readfds);
        if (fp = (FILE *)__fp[i]) {
          if (fp->_fdflags & FDFL_SOCKET) {
            FD_SET(fp->_handle,&tcpread);
            nsock++;
            if (fp->_handle >= tcp_nfds)
              tcp_nfds = fp->_handle + 1;
          }
          else if (!(fp->_fdflags & FDFL_DIRLOCK)) {
            if ((fp->_fcntl & O_ACCMODE) != O_WRONLY) {
              if (fp->_fdflags & FDFL_INTERACTIVE) {
                FD_SET(i,&blockfds);
                nblock++;
              }
              else {
                FD_SET(i,readfds);
                nfile++;
              }
            }
          }
          else
            return -1;  /* EBADF */
        }
        else
          return -1;  /* EBADF */
      }
    }
  }

  if (writefds) {
    /* scan write-fd_set for files and sockets */

    for (i=0; i<nfds; i++) {
      if (FD_ISSET(i,writefds)) {
        FD_CLR(i,writefds);
        if (fp = (FILE *) __fp[i]) {
          if (fp->_fdflags & FDFL_SOCKET) {
            FD_SET(fp->_handle,&tcpwrite);
            nsock++;
            if (fp->_handle >= tcp_nfds)
              tcp_nfds = fp->_handle + 1;
          }
          else if (!(fp->_fdflags & FDFL_DIRLOCK)) {
            if ((fp->_fcntl & O_ACCMODE) != O_RDONLY) {
              FD_SET(i,writefds);
              nfile++;
            }
          }
          else
            return -1;  /* EBADF */
        }
        else
          return -1;  /* EBADF */
      }
    }
  }

  if (exceptfds) {
    /* scan exception-fd_set for sockets, ignore other files */

    for (i=0; i<nfds; i++) {
      if (FD_ISSET(i,exceptfds)) {
        FD_CLR(i,exceptfds);
        if (fp = (FILE *) __fp[i]) {
          if (fp->_fdflags & FDFL_SOCKET) {
            FD_SET(fp->_handle,&tcpexcept);
            nsock++;
            if (fp->_handle >= tcp_nfds)
              tcp_nfds = fp->_handle + 1;
          }
        }
        else
          return -1;  /* EBADF */
      }
    }
  }

  errno = 0;

  if (n = nfile) {

    /* There are already non-blocking files ready. So just check the
       sockets and blocking files with zero-timeout, to see home many
       of them are ready too. */

    if (nblock) {
      n += poll_interactive(readfds,&blockfds,nfds,0);
    }
    if (nsock) {
      i = __socket_select(tcp_nfds,&tcpread,&tcpwrite,&tcpexcept,&polltv,0);
      if (i < 0)
        return -1;
      if (i > 0) {
        amitcp2fd(readfds,&tcpread,tcp_nfds);
        amitcp2fd(writefds,&tcpwrite,tcp_nfds);
        amitcp2fd(exceptfds,&tcpexcept,tcp_nfds);
        n += i;
      }
    }
  }

  else {  /* no non-blocking files were in the sets */

    if (nblock && !nsock) {
      /* check interactive, blocking files only */
      unsigned long t;

      if (timeout) {
        t = (timeout->tv_sec > MAX_WAIT_SECS) ?
            MAX_WAIT_MICROS : (timeout->tv_sec * 1000000 + timeout->tv_usec);
        t /= nblock;
      }
      else
        t = WAIT_MICROS;

      n = poll_interactive(readfds,&blockfds,nfds,0);
      while (n == 0) {
        /* wait sequentially for all files until timeout reached */
        n = poll_interactive(readfds,&blockfds,nfds,t);
        n += poll_interactive(readfds,&blockfds,nfds,0);
        if (timeout)
          break;
      }
    }

    else {
      /* first check if any interactive files are ready */
      if (nblock)
        n = poll_interactive(readfds,&blockfds,nfds,0);

      if (n == 0) {
        if (nblock) {
          if (timeout) {
            i = __socket_select(tcp_nfds,&tcpread,&tcpwrite,&tcpexcept,timeout,0);
          }
          else {
            /* infinte timeout, so check for files in between */
            polltv.tv_usec = WAIT_MICROS;
            while (n+i == 0) {
              i = __socket_select(tcp_nfds,&tcpread,&tcpwrite,&tcpexcept,&polltv,0);
              if (i >= 0)
                n = poll_interactive(readfds,&blockfds,nfds,0);
            }
          }
        }
        else {
          if (nsock) {
            /* sockets only, apply full timeout */
            i = __socket_select(tcp_nfds,&tcpread,&tcpwrite,&tcpexcept,timeout,0);
          }
          else {
            /* No sockets, no files and no interactive files, so nothing here
               can ever become ready and the only thing to wait on is the
               timeout.

               timeout == NULL USED TO BE DEREFERENCED HERE.  The three reads
               below -- tv_sec twice and tv_usec -- had no NULL guard, although
               this same function checks timeout at :112, :246, :259 and :271,
               so NULL is plainly expected everywhere else.
               select(0, NULL, NULL, NULL, NULL) reached it: nfds == 0 makes the
               three scanning loops no-ops, so nfile, nblock and nsock are all
               zero, and there is no earlier nfds == 0 guard -- :107-110 only
               clamps nfds downward.  Pre-existing (0c95b85, 2021) at the tv_sec
               test and the usleep call; 349b27e added the two reads inside the
               WaitTime argument.

               POSIX: a NULL timeout means block until a descriptor is ready,
               and with no descriptors that is indefinitely -- so wait in chunks
               instead of returning early.  SIGBREAKF_CTRL_C is in the mask on
               every chunk, so Ctrl-C always breaks out.  WaitTime()'s FIRST
               ARGUMENT IS A SIGNAL MASK (powerpc.library LVO -552,
               powerpc/powerpc_protos.h:106); a mask of 0 would make this
               wait uninterruptible. */
            if (!timeout)
              {
              for (;;)
                {
                if (WaitTime(SIGBREAKF_CTRL_C, MAX_WAIT_MICROS)
                    & SIGBREAKF_CTRL_C)
                  {
                  errno = EINTR;
                  return -1;
                  }
                }
              }

            if (timeout->tv_sec)
              {
              /* nanosleep.c:78 is the pattern.  NOT usleep.c:33-40, which the
                 comment here used to cite: usleep.c:37's raise(SIGABRT) is dead
                 code, because kill.c:20 handles only SIGTERM and SIGINT and
                 usleep.c:38 overwrites the EINVAL it leaves. */
              ULONG sigs = WaitTime(SIGBREAKF_CTRL_C,
                                    (timeout->tv_sec > MAX_WAIT_SECS) ?
                                    MAX_WAIT_MICROS :
                                    timeout->tv_sec * 1000000);

              if (sigs & SIGBREAKF_CTRL_C)
                {
                errno = EINTR;
                return -1;
                }
              }

            /* usleep(0) returns -1 and sets EINVAL (usleep.c:27).  The -1 was
               dropped -- i is assigned below regardless -- but errno was left
               at EINVAL on a select() that then returned 0 successfully,
               undoing the errno = 0 at :216.  tv_usec == 0 means there is
               nothing to wait for.
               This also makes select(..., &{0, 0}), the documented poll idiom,
               return at once with errno untouched. */
            if (timeout->tv_usec)
              usleep(timeout->tv_usec);
            i = 0;
          }
        }
      }
      else {
        /* file data ready, now we only have to poll the sockets */
        i = __socket_select(tcp_nfds,&tcpread,&tcpwrite,&tcpexcept,&polltv,0);
      }

      if (i < 0)
        return -1;
      if (i > 0) {
        amitcp2fd(readfds,&tcpread,tcp_nfds);
        amitcp2fd(writefds,&tcpwrite,tcp_nfds);
        amitcp2fd(exceptfds,&tcpexcept,tcp_nfds);
        n += i;
      }
      if (nblock)
        n += poll_interactive(readfds,&blockfds,nfds,0);
    }
  }

  return n;
}
