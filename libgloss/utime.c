/*
 * $Id$
 *
 * Adapted for NewLib3 by Dennis van der Boon in 2019
 */

#pragma pack(push,2)
#include <proto/dos.h>
#include <devices/timer.h>
#pragma pack(pop)

#include <sys/time.h>
#include <sys/syslimits.h>
#include <utime.h>
#include <time.h>
#include <string.h>
#include <errno.h>

#define SECSPERDAY (24L * 60L * 60L)

#include "amigapath.h"
extern void __seterrno(void);

int utime(const char *file, const struct utimbuf *timep)
{ struct timeval times[2],*t=NULL;

  if (timep) {
    t = &times[0];
    t[0].tv_sec  = timep->actime;
    t[0].tv_usec = 0;
    t[1].tv_sec  = timep->modtime;
    t[1].tv_usec = 0;
  }

  return utimes(file,t);
}

int utimes(const char *file, const struct timeval *times)
{ struct DateStamp d;
  const char *dos_name;

  if (file == NULL) {
    errno = EFAULT;
    return -1;
  }

  if (times) {
    struct timeval modtime = times[1];
    time_t t;

    /* a whole second of microseconds belongs in tv_sec, so this is >=, not >:
       1000000 used to stay in tv_usec and then divide to 50 ticks, one tick
       past the second it should have carried into */
    if (modtime.tv_usec >= 1000000) {
      modtime.tv_sec += (modtime.tv_usec / 1000000);
      modtime.tv_usec %= 1000000;
    }
    t = modtime.tv_sec;
#if 0
    extern long timezone;
#endif
    t -= (2922L * SECSPERDAY);	/* Datestamps start from Jan 1, 1978, unix
				   time from Jan 1, 1970, i.e., 2922 days
				   earlier! */
#if 0
    t -= timezone;	/* Adjust for local time */
#endif
    d.ds_Days = t / SECSPERDAY;
    t %= SECSPERDAY;
    d.ds_Minute = t / 60L;
    t %= 60L;
    d.ds_Tick = t * 50 + (modtime.tv_usec / 20000);
  }else{
    DateStamp(&d);
  }

  if (strlen(file) >= PATH_MAX) {
    errno = ENAMETOOLONG;
    return -1;
  }
  dos_name = __amigapath(file);

  if (SetFileDate((STRPTR)dos_name, &d)) {
    errno = 0;
    return 0;
  }else{
    /* was unconditionally ENOENT, whatever DOS actually said */
    __seterrno();
    return -1;
  }
}
