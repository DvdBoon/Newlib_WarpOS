/*
 * $Id$
 *
 * Adapted for NewLib3 by Dennis van der Boon in 2019
 */

#include <stdlib.h>
#include <stdio.h>
#include <malloc.h>

#pragma pack(push,2)
#include <powerpc/powerpc_protos.h>
#pragma pack(pop)

#include <errno.h>

extern size_t __memamiga_avail(void *ptr);

void *realloc(void *ptr, size_t size)
{
  if (!ptr)
    {
    return malloc(size);
    }

  if (!size)
    {
    free(ptr);
    return NULL;
    }

  /* THE OVER-READ.  This was "CopyMemPPC (ptr, a, size)", and size is the NEW
     size: growing a block read that many bytes out of the OLD, smaller one.
     CopyMemPPC's argument order is source, dest, size -- from the definition,
     not from use: functionsppc.c:3421 declares
     myCopyMemPPC(__reg("r3") PowerPCBase, __reg("r4") APTR source,
                  __reg("r5") APTR dest, __reg("r6") ULONG size)
     and Internalsppc.h:314 matches, while powerpc_protos.h:67 maps
     CopyMemPPC(v1,v2,v3) onto r4, r5, r6 in that order.
     The bound was available all along: memamiga() writes the block's total
     size and base into the 12-byte header it puts before every pointer
     (malloc.c:36-41), and __memamiga_avail() turns those into the usable
     byte count.  POSIX preserves the contents up to the LESSER of the two
     sizes, which is what the clamp below does. */
  size_t avail = __memamiga_avail(ptr);
  LONG *a;

  if (avail == 0)
    {
    /* Not one of our blocks: the cookie did not match, so the header cannot
       be trusted and neither can any copy length derived from it. */
    errno = EINVAL;
    return NULL;
    }

  a = malloc(size);
  if (!a)
    return a;			/* malloc() now sets ENOMEM */

  CopyMemPPC (ptr, a, (size < avail) ? size : avail);
  free(ptr);
  return a;
}
