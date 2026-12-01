/* Gate 1: does defining _RETARGETABLE_LOCKING move anything in FILE or
   struct _reent?  Compile-only - each array's SIZE encodes the offset, so
   nm --print-size reports it without the program ever running.  +1 keeps a
   zero offset from producing a zero-length array.  */

#include <stdio.h>
#include <reent.h>
#include <stddef.h>

char z_off_p       [offsetof(FILE, _p)        + 1];
char z_off_flags   [offsetof(FILE, _flags)    + 1];
char z_off_file    [offsetof(FILE, _file)     + 1];
char z_off_bf      [offsetof(FILE, _bf)       + 1];
char z_off_lbfsize [offsetof(FILE, _lbfsize)  + 1];
char z_off_cookie  [offsetof(FILE, _cookie)   + 1];
char z_off_lock    [offsetof(FILE, _lock)     + 1];
char z_off_mbstate [offsetof(FILE, _mbstate)  + 1];
char z_off_flags2  [offsetof(FILE, _flags2)   + 1];
char z_off_handle  [offsetof(FILE, _handle)   + 1];
char z_off_amode   [offsetof(FILE, _amode)    + 1];
char z_off_fdflags [offsetof(FILE, _fdflags)  + 1];
char z_off_ofl     [offsetof(FILE, _open_flags) + 1];
char z_off_fcntl   [offsetof(FILE, _fcntl)    + 1];
char z_off_nestcnt [offsetof(FILE, _nestcnt)  + 1];
char z_siz_FILE    [sizeof(FILE)];
char z_siz_reent   [sizeof(struct _reent)];
char z_siz_lockfld [sizeof(((FILE *)0)->_lock)];
