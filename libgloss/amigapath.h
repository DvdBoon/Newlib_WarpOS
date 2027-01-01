#ifndef _AMIGAPATH_H
#define _AMIGAPATH_H

#include <stddef.h>

size_t __amigapath_size(const char *path);
char *__amigapath_to(char *name, const char *path);

/* The name for DOS of a Un*x style path: path itself, or a new name in memory
   of the calling function, where no other thread can change it.  It is gone
   when that function returns.  NULL with EFAULT for a NULL path.  This is
   alloca(): not in a loop, and not as an argument of another call.  */
#define __amigapath(path) \
  ({ const char *__path = (path); \
     size_t __size = __amigapath_size(__path); \
     __size ? __amigapath_to(__builtin_alloca(__size), __path) \
	    : (char *)__path; })

#endif
