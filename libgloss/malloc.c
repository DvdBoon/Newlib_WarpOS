/*
 * $Id$
 *
 * Adapted for NewLib3 by Dennis van der Boon in 2019
 */

#include <stdlib.h>
#include <stdio.h>
#include <malloc.h>
#include <errno.h>

#pragma pack(push,2)
#include <powerpc/powerpc_protos.h>
#pragma pack(pop)

#define MAGIC_COOKIE 0x07041776

static void *__mempool;

void *memamiga(size_t align, size_t nbytes)
{
  void *a = NULL;
  void *ptr;
  size_t size;

  if (align < 32)		/* align is size_t, so the old "align >= 0 &&" was always true */
    align = 32;
  if ((align & -align) != align)
    {
    /* Neither failure return set errno, and this one function is the root of
       all four allocators: mallocglue.c:54 malloc, :33 calloc, :60 memalign
       and realloc.c:29 via malloc all end here.  AllocPooledPPC appears
       exactly once in the tree (:30 below) and nothing on the path to it
       touched errno, so every allocation failure in every program reported
       whatever errno happened to hold.  libcwos.a defines none of malloc,
       calloc, realloc, memalign or memamiga -- checked with nm -- so these
       are the definitions that ship and there is no newlib fallback that
       would have set it.
       A non-power-of-two alignment is a bad argument, not exhaustion, and
       only memalign() can reach it: malloc and calloc pass 32. */
    errno = EINVAL;
    return NULL;
    }
  size = nbytes + align + 32;
  a = AllocPooledPPC(__mempool, size);
  if (!a)
    {
    errno = ENOMEM;
    return a;
    }
  ptr = (void*)((ULONG)a + align+31 & -align);

  char *b = ptr;
  int *memloc = (int*)(&b[-4]);
  int *memsize = (int*)(&b[-8]);
  int *cookie = (int*)(&b[-12]);
  *cookie = (ULONG)MAGIC_COOKIE;
  *memloc = (ULONG)a;
  *memsize = (ULONG)size;			//Original WOS saves size. MOS emulation of
  return ptr;					//WOS apparently does not...
}


/* The usable bytes at ptr, or 0 if this is not one of our blocks.
   realloc() needs this and the header layout belongs here, not duplicated
   there: MAGIC_COOKIE is static to this file and a second copy of a magic
   number in another file is exactly the kind of thing that drifts.
   The payload is the whole pooled block minus the header offset, because
   memamiga() records the TOTAL it asked AllocPooledPPC for (nbytes + align +
   32) and not the caller's nbytes -- so this is an upper bound on what the
   caller could legally have written, which is what a copy must be clamped to.
   NOTE a deliberate divergence from free() below: free() answers a bad cookie
   with "asm(.long 0)", an illegal instruction, to stop on corruption.  This
   returns 0 instead and lets the caller report EINVAL, because aborting
   inside realloc() would be a new crash site that nobody asked for. */
size_t __memamiga_avail(void *ptr)
{
  char *b = ptr;
  int *cookie, *memsize, *memloc;
  ULONG total, base, off;

  if (ptr == NULL)
    return 0;
  cookie  = (int*)(&b[-12]);
  memsize = (int*)(&b[-8]);
  memloc  = (int*)(&b[-4]);
  if (*cookie != MAGIC_COOKIE)
    return 0;
  total = (ULONG)*memsize;
  base  = (ULONG)*memloc;
  off   = (ULONG)ptr - base;
  if (off >= total)
    return 0;
  return (size_t)(total - off);
}


void free(void *ptr)
{
  if ((ptr != NULL))
  {
    void* a;
    char *b = ptr;
    ULONG c;
    int *cookie = (int*)(&b[-12]);
    if (*cookie != MAGIC_COOKIE)
    	asm(".long 0\n"); //Memory corruption
    int *memloc = (int*)(&b[-4]);
    int *memsize = (int*)(&b[-8]);
    a = (void*)*memloc;
    c = (ULONG)*memsize;
    FreePooledPPC(__mempool, a, c);
  }
}


void __initmalloc(void)
{
	__mempool = CreatePoolPPC(MEMF_ANY, 0x100000, 0x80000);
}


void __exitmalloc(void)
{
	DeletePoolPPC(__mempool);
}

  static void *const __hunkctor_init_initmalloc[2]
    __attribute__((section(".init"), used)) = { (void *) __initmalloc, (void *) 110 };
  static void *const __hunkctor_fini_exitmalloc[2]
    __attribute__((section(".fini"), used)) = { (void *) __exitmalloc, (void *) 110 };
