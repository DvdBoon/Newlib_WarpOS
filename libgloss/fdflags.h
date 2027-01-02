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
/* Not __lock_close_recursive: that macro is empty here, because only lockwos.c
   is compiled with _RETARGETABLE_LOCKING.  */
void __retarget_lock_close_recursive(void *);
#endif

extern int *__fp;
extern int __maxfd;

/* Finding a free number in __fp and taking it must be one step, so the table,
   __maxfd and _nestcnt change under this lock.  fclose and freopen get here
   with stdio's locks held: take no other lock and make no DOS or socket call
   under it.  */
void __fd_lock (void);
void __fd_unlock (void);

/* For chmod() and close(): chmod() uses the handles of open files, and both
   set the mode.  DOS calls are fine under this one.  Take it before
   __fd_lock(), never after it.  */
void __new_file_lock (void);
void __new_file_unlock (void);

int __take_fd (FILE *fp, int from);
int __dup_fd (int fd, int from);
int __close_fd (int file, int from, FILE *next);
int __set_mode (const char *path, mode_t mode, int flags);

/* open() takes a FILE from stdio and never makes it a stream, so _flags
   stays 1.  Give such a FILE back; fclose() does it for a stream.  */
static inline void release_raw_file(FILE *fp)
{
#ifndef __SINGLE_THREAD__
  __sfp_lock_acquire();
  __retarget_lock_close_recursive((void *)fp->_lock);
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
#define FDFL_OPENING          (1<<7)  /* has its number, but no handle yet */
#define FDFL_FILE             (1<<8)  /* chmod() may ask DOS about the handle */
#define FDFL_CHMOD            (1<<9)  /* chmod() is changing this file */

#endif