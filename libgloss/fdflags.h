/*
 * $Id$
 *
 * Adapted for NewLib3 by Dennis van der Boon in 2018
 */


#ifndef FILEDESC_FLAGS
#define FILEDESC_FLAGS

#include <stdio.h>
#include <sys/lock.h>

#ifndef __SINGLE_THREAD__
void __sfp_lock_acquire(void);
void __sfp_lock_release(void);
#endif

/* open() takes a FILE from stdio and never makes it a stream, so _flags
   stays 1.  Give such a FILE back; fclose() does it for a stream.  */
static inline void release_raw_file(FILE *fp)
{
#ifndef __SINGLE_THREAD__
  __sfp_lock_acquire();
  __lock_close_recursive(fp->_lock);
#endif
  fp->_flags = 0;
#ifndef __SINGLE_THREAD__
  __sfp_lock_release();
#endif
}

#define FDFL_STDIO            (1<<0)  /* never close */
#define FDFL_INTERACTIVE      (1<<1)  /* tty */
#define FDFL_DIRLOCK          (1<<2)  /* file is a lock, not a handle! */
#define FDFL_SOCKET           (1<<3)  /* file is a socket fd (AmiTCP) */
#define FDFL_MODESET          (1<<4)  /* try to set mode on close() */
#define FDFL_FLOCKED          (1<<5)  /* locked by flock() */
#define FDFL_DELETE           (1<<6)  /* tmpfile(): delete on close() */

#endif