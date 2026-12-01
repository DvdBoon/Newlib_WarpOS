/*
 * $Id$
 *
 * Adapted for NewLib3 by Dennis van der Boon in 2019
 */

#include <stdlib.h>
#include <stdio.h>
#include <malloc.h>
#include <string.h>
#include <errno.h>

#pragma pack(push,2)
#include <powerpc/powerpc_protos.h>
#pragma pack(pop)

extern void *memamiga(size_t align, size_t nbytes);

void *_malloc_r(struct _reent *re, size_t size)
{
  return malloc(size);
}


void *_realloc_r(struct _reent *re, void *ptr, size_t size)
{
  return realloc(ptr, size);
}


void *calloc(size_t num, size_t size)
{
  void * ptr;
  ptr = memamiga(32L, num*size);
  if (ptr)
    memset (ptr, 0, num*size);
  return ptr;
}


void *_calloc_r(struct _reent *re, size_t num, size_t size)
{
  return calloc(num, size);
}


void *_memalign_r(struct _reent *re, size_t align, size_t nbytes)
{
  return memalign(align, nbytes);
}


void *malloc(size_t size)
{
  return memamiga(32L, size);
}


void *memalign (size_t align, size_t nbytes)
{
  return memamiga(align, nbytes);
}


/* posix_memalign was declared (stdlib.h:288) and defined NOWHERE under /gg, so
   aligned_alloc() -- a C11 function shipped in libcwos.a as
   lib_a-aligned_alloc.o -- could not be linked at all: newlib's
   aligned_alloc.c:35 is "error = posix_memalign(&p, alignment, size)".
   Measured, not inferred: linking a caller failed with "undefined reference to
   posix_memalign" both at -O0 with the result escaping and with -u
   aligned_alloc forcing the member in (an -O2 caller proves nothing, the
   compiler deletes the unused allocation).  newlib ships no generic
   implementation -- only machine/spu, sys/linux and an RTEMS stub, none of
   which this target builds -- so it belongs here, beside memalign.

   It returns an error NUMBER rather than setting errno and returning -1, which
   is why the two failures have to be told apart here instead of being read off
   a NULL return.  */
int posix_memalign (void **memptr, size_t alignment, size_t size)
{
  void *p;

  /* There is deliberately NO "if (memptr == NULL) return EINVAL" here.  I
     wrote one, and the build refused it twice over: stdlib.h:288 declares this
     __nonnull((1)), so -Wall -Wextra gives "nonnull argument 'memptr' compared
     to NULL" [-Wnonnull-compare] -- a sixth warning in a file that had five --
     AND gcc then DELETED the comparison, measured in the disassembly, which
     held no test of r3 before the store through it.  A guard that warns and
     protects nothing is worse than none, and glibc does not check either: the
     attribute IS the contract, and passing NULL is undefined behaviour.

     A power of two that is at least sizeof(void *) is necessarily a multiple
     of it, so these two tests are the whole POSIX requirement.

     They cannot be left to memamiga: memamiga:7-8 raises any alignment below
     32 to 32 BEFORE its power-of-two test at :9, so memalign(3, n) succeeds
     there with 32-byte alignment, while POSIX requires EINVAL.  Over-aligning
     a valid request is fine -- a request for 8 that is honoured at 32 still
     satisfies the caller -- but accepting an invalid one is not.  */
  if (alignment < sizeof(void *) || (alignment & (alignment - 1)) != 0)
    return EINVAL;

  p = memalign(alignment, size);
  if (p == NULL)
    return ENOMEM;	/* the only remaining failure: memamiga:27 AllocPooledPPC */

  *memptr = p;
  return 0;
}


void _free_r(struct _reent *re, void *ptr)
{
  return free(ptr);
}
