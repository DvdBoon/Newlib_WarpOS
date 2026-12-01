/* Exercises the new pathconf().  libstdc++ only ever asks for
   _PC_PATH_MAX, which is the first line below.  */

#include <stdio.h>
#include <errno.h>
#include <unistd.h>

static void
show (const char *label, const char *path, int name)
{
  long r;

  errno = 0;
  r = pathconf (path, name);
  printf ("%-22s = %ld   errno=%d\n", label, r, errno);
}

int
main (void)
{
  show ("_PC_PATH_MAX", ".", _PC_PATH_MAX);
  show ("_PC_NAME_MAX", ".", _PC_NAME_MAX);
  show ("_PC_LINK_MAX", ".", _PC_LINK_MAX);
  show ("invalid name 999", ".", 999);

  errno = 0;
  printf ("NULL path              = %ld   errno=%d\n",
          pathconf (NULL, _PC_PATH_MAX), errno);

  return 0;
}
