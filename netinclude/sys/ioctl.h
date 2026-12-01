/*
 * POSIX Compatibility Library for AmigaOS
 *
 * Written by Frank Wille <frank@phoenix.owl.de> in 2003
 *
 * $Id: ioctl.h,v 1.1 2005/04/11 21:46:13 phx Exp $
 */

#ifndef _SYS_IOCTL_H_
#define _SYS_IOCTL_H_

/* @@@ tty stuff */

#include <sys/filio.h>
#include <sys/sockio.h>
/* @@@ other io includes are missing */

#ifndef _KERNEL
/* Guarded so a C++ caller binds the C symbol.  Without this the
   declaration takes C++ linkage and the call mangles to
   _Z5ioctlimz, which nothing defines: libglosswos.a's ioctl.o is
   compiled as C and exports plain `ioctl'.  libstdc++'s
   __basic_file<char>::showmanyc() is one such caller.  */
#ifdef __cplusplus
extern "C" {
#endif
int ioctl(int, unsigned long, ...);
#ifdef __cplusplus
}
#endif
#endif

#endif  /* _SYS_IOCTL_H_ */
