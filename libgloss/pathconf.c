/*
 * pathconf() for WarpOS.  newlib ships implementations only under
 * libc/sys/linux and libc/sys/sysvi386, so this target had none and
 * libstdc++'s std::filesystem (fs_ops.o, cow-fs_ops.o) left it undefined at
 * link time.  Its only use there is
 *
 *     long path_max = pathconf(".", _PC_PATH_MAX);
 *
 * in fs_ops.cc, to size a read_symlink() buffer; -1 makes it fall back to
 * 1024 and it caps the value at 10240.
 *
 * POSIX: for a recognised name whose limit is indeterminate, return -1 and
 * leave errno alone.  For an unrecognised name, return -1 with EINVAL.  Only
 * the two limits that can be pointed at a definition are answered here;
 * everything else is reported as indeterminate rather than guessed.
 */

#include "config.h"
#include <_ansi.h>
#include <_syslist.h>
#include <errno.h>
#include <limits.h>
#include <sys/unistd.h>

long _pathconf (const char *path, int name) __attribute__((alias("pathconf")));

long
pathconf (const char *path,
          int name)
{
  if (path == NULL)
    {
      errno = EINVAL;
      return -1;
    }

  switch (name)
    {
    case _PC_PATH_MAX:
      /* AmigaOS sets no path length of its own; PATH_MAX is what this C
       * library promises - newlib limits.h: "#define PATH_MAX 4096".
       */
      return PATH_MAX;

    case _PC_NAME_MAX:
      /* dos/dos.h, struct FileInfoBlock:
       *     char fib_FileName[108]; "Null terminated. Max 30 chars used
       *     for now"
       * 107 usable bytes is the structural limit of what Examine() can hand
       * back, whatever a given filesystem accepts.
       *
       * Note this deliberately disagrees with the NAME_MAX macro, which a
       * warpup compile expands to 255 (from sys/syslimits.h, reached via
       * limits.h).  That 255 is a generic value; 107 is what this system can
       * actually return.  Chosen knowingly - a caller sizing a buffer by the
       * macro is safe either way, and one asking pathconf gets the truth.
       */
      return 107;

    /* Recognised, but no value for them can be pointed at anything on this
     * system, so report them indeterminate and leave errno untouched.
     */
    case _PC_LINK_MAX:
    case _PC_MAX_CANON:
    case _PC_MAX_INPUT:
    case _PC_PIPE_BUF:
    case _PC_CHOWN_RESTRICTED:
    case _PC_NO_TRUNC:
    case _PC_VDISABLE:
    case _PC_ASYNC_IO:
    case _PC_PRIO_IO:
    case _PC_SYNC_IO:
    case _PC_FILESIZEBITS:
    case _PC_2_SYMLINKS:
    case _PC_SYMLINK_MAX:
    case _PC_ALLOC_SIZE_MIN:
    case _PC_REC_INCR_XFER_SIZE:
    case _PC_REC_MAX_XFER_SIZE:
    case _PC_REC_MIN_XFER_SIZE:
    case _PC_REC_XFER_ALIGN:
    case _PC_TIMESTAMP_RESOLUTION:
      /* _PC_POSIX_PERMISSIONS, _PC_POSIX_SECURITY and _PC_CASE_INSENSITIVE
       * are deliberately absent: sys/unistd.h defines them only inside
       * #ifdef __CYGWIN__, so naming them here does not compile.  They fall
       * to the default arm below.
       */
      return -1;

    default:
      errno = EINVAL;
      return -1;
    }
}
