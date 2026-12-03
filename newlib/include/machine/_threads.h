/*
 * machine/_threads.h -- the target types for C11 <threads.h> on WarpOS.
 *
 * Written 3 Dec 2026.  threads.h:30 includes this file for the five types
 * its declarations at :54-91 use, and upstream newlib ships a copy only
 * under libc/sys/rtems/include/machine/, so this target had none and
 * including <threads.h> failed with exactly one error.
 *
 * C11 threads here are a WRAPPER OVER PTHREADS, not a second threading
 * implementation: every type below is a typedef of the port's own pthread
 * type, so a C11 mtx_t IS a pthread_mutex_t and the two interfaces can be
 * mixed in one program.  The library side is threads.c in the pthreads
 * port, so a C11 program links with -lpthread, which it would need anyway.
 *
 * The port's pthread types, read from pthread.h:
 *      pthread_t        unsigned int                      :54
 *      pthread_key_t    unsigned int                      :55
 *      pthread_once_t   struct pthread_once {done,started,lock}  :101-108
 *      pthread_mutex_t  struct pthread_mutex              :136
 *      pthread_cond_t   struct pthread_cond               :174
 *
 * WHY _POSIX_THREADS IS DEFINED HERE: pthread.h:24 gates its whole body on
 * that macro, and every working build in this port passes -D_POSIX_THREADS
 * on the command line (scripts/pthbuild3.sh:30, scripts/pthtest.sh:11,
 * scripts/relocerr.sh:7, scripts/stripinstall.sh:90, and the pthreads
 * Makefile:8).  A program including <threads.h> should not have to know
 * that, so this file sets it before including pthread.h.  That leaves the
 * macro defined afterwards -- which is what pthread.h:415-416 does anyway.
 */

#ifndef _MACHINE__THREADS_H_
#define	_MACHINE__THREADS_H_

#ifndef _POSIX_THREADS
#define	_POSIX_THREADS
#endif

/* time.h BEFORE pthread.h, deliberately: pthread.h:444 calls nanosleep,
   and threads.h includes this file (:30) before it includes time.h (:31),
   so without this the chain produces "implicit declaration of function
   'nanosleep'" from inside pthread.h.  Measured: the warning appears with
   the includes the other way round and is gone with this order.  */
#include <time.h>
#include <pthread.h>

/* pthread_cond_t, pthread.h:174 */
typedef pthread_cond_t cnd_t;

/* pthread_mutex_t, pthread.h:136.  mtx_init's mtx_recursive flag is served
   by pthread_mutexattr_settype (PTHREAD_MUTEX_RECURSIVE, pthread.h:117),
   so one type covers all three C11 mutex kinds.  */
typedef pthread_mutex_t mtx_t;

/* pthread_t, pthread.h:54 */
typedef pthread_t thrd_t;

/* pthread_key_t, pthread.h:55 */
typedef pthread_key_t tss_t;

/* pthread_once_t, pthread.h:101-108 */
typedef pthread_once_t once_flag;

/* PTHREAD_ONCE_INIT, pthread.h:110 -- {0, -1, 0}, three fields, so this
   must be the pthread macro and not RTEMS's single-field { 0 }.  */
#define	ONCE_FLAG_INIT	PTHREAD_ONCE_INIT

/* PTHREAD_DESTRUCTOR_ITERATIONS, pthread.h:48 */
#define	TSS_DTOR_ITERATIONS	PTHREAD_DESTRUCTOR_ITERATIONS

#endif /* _MACHINE__THREADS_H_ */
