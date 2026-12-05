/*
 * POSIX Compatibility Library for AmigaOS
 *
 * Written by Frank Wille <frank@phoenix.owl.de> in 2003
 *
 * $Id$
 */

#ifndef _DIRENT_H_
#define _DIRENT_H_

#ifdef __cplusplus
extern "C" {
#endif

#include <sys/types.h>
#include <sys/dirent.h>

typedef void *DIR;  /* DIR is private! */


/* Prototypes */

int closedir(DIR *);
DIR *opendir(const char *);
struct dirent *readdir(DIR *);
void rewinddir(DIR *);

/* Implemented for this port in libgloss/scandir.c.
 *
 * THE GUARD AND THE SIGNATURES ARE NEWLIB'S OWN, copied from the stock
 * dirent.h this port replaced -- kept at
 * /gg/ppc-warpos/newlib/include/dirent.h_orig, which declares alphasort at
 * :47 and scandir at :63-65 under exactly this condition (:46, :62).
 *
 * What was here before was `#if !defined(_POSIX_C_SOURCE)` with both
 * comparators typed (const void *, const void *).  That guard is ALWAYS FALSE:
 * :16 includes <sys/types.h>, and <sys/types.h> alone defines
 * _POSIX_C_SOURCE -- measured with a probe.  So the two declarations were dead
 * code that no caller could ever see, which is also why newlib's own
 * scandir.c can include this header and define a differently-typed alphasort
 * without a clash.  Measured here: __POSIX_VISIBLE is 200809, so the condition
 * below is true and the declarations are now actually visible.
 */
#if __MISC_VISIBLE || __POSIX_VISIBLE >= 200809 || __XSI_VISIBLE >= 700
int scandir(const char *, struct dirent ***, int (*)(const struct dirent *),
            int (*)(const struct dirent **, const struct dirent **));
int alphasort(const struct dirent **, const struct dirent **);
#endif

#ifdef __cplusplus
}
#endif

#endif /* _DIRENT_H_ */
