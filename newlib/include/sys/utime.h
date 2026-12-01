#ifndef _SYS_UTIME_H
#define _SYS_UTIME_H

/* Needed and not included by this file: see the header sweep of
   1 Dec 2026.  Added for the WarpOS port. */
#include <sys/types.h>

/* This is a dummy <sys/utime.h> file, not customized for any
   particular system.  If there is a utime.h in libc/sys/SYSDIR/sys,
   it will override this one.  */

#ifdef __cplusplus
extern "C" {
#endif

struct utimbuf 
{
  time_t actime;
  time_t modtime; 
};

int utime(const char *file, const struct utimbuf *timep);

#ifdef __cplusplus
};
#endif

#endif /* _SYS_UTIME_H */
