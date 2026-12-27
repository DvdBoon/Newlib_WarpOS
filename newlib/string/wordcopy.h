/* Forward and backward copies shared by memcpy and memmove.

   Every access is aligned to its own size and touches at least one byte of the
   block; when source and target are at different offsets whole words are read
   and shifted together.  From 64 bytes on, 32 bytes per round go through four
   FPU registers when both addresses are equal modulo 8.

   The target is volatile to keep the stores in the order written here: rising
   addresses inside every round.  A version that gcc 9.2 had storing at 4, 8, 12,
   0 took three times as long to copy a 640x480 picture to a graphics card
   (22.4 ms against 7.5 ms, measured 28 Dec 2026).  Makefile.libc checks the
   order in the machine code.  No dcbz here: the target can be a card.  */

typedef unsigned short HALF __attribute__ ((__may_alias__));
typedef unsigned int WORD __attribute__ ((__may_alias__));
typedef double DBL __attribute__ ((__may_alias__));

#define LOW_BITS(P, M) ((unsigned long)(P) & (M))
#define ODD(P, Q, M) (((unsigned long)(P) | (unsigned long)(Q)) & (M))
#define MERGE(HI, LO) (((HI) << left) | ((LO) >> right))
#define SMALLEST 8
#define BYTE_AT(D, S, I) \
  (((volatile char *)(D))[I] = ((const char *)(S))[I])
#define HALF_AT(D, S) (*(volatile HALF *)(D) = *(const HALF *)(S))

static __inline__ void
__inhibit_loop_to_libcall
copy_even (char *dst, const char *src, size_t len)
{
  volatile WORD *d = (volatile WORD *)dst;
  const WORD *s = (const WORD *)src;
  unsigned int a, b, c, e;

  if (len >= 64 && LOW_BITS (d, 4) == LOW_BITS (s, 4))
    {
      volatile DBL *dd;
      const DBL *ds;
      double w, x, y, z;

      if (LOW_BITS (d, 4))
	{
	  *d++ = *s++;
	  len -= 4;
	}
      dd = (volatile DBL *)d;
      ds = (const DBL *)s;
      do
	{
	  w = ds[0];
	  x = ds[1];
	  y = ds[2];
	  z = ds[3];
	  dd[0] = w;
	  dd[1] = x;
	  dd[2] = y;
	  dd[3] = z;
	  ds += 4;
	  dd += 4;
	  len -= 32;
	}
      while (len >= 32);
      d = (volatile WORD *)dd;
      s = (const WORD *)ds;
    }
  while (len >= 16)
    {
      a = s[0];
      b = s[1];
      c = s[2];
      e = s[3];
      d[0] = a;
      d[1] = b;
      d[2] = c;
      d[3] = e;
      s += 4;
      d += 4;
      len -= 16;
    }
  if (len & 8)
    {
      a = s[0];
      b = s[1];
      d[0] = a;
      d[1] = b;
      s += 2;
      d += 2;
    }
  if (len & 4)
    *d++ = *s++;
  if (len & 2)
    {
      HALF_AT (d, s);
      if (len & 1)
	BYTE_AT (d, s, 2);
    }
  else if (len & 1)
    BYTE_AT (d, s, 0);
}

static __attribute__ ((__noinline__, __unused__)) void *
__inhibit_loop_to_libcall
copy_odd (char *dst0, const char *src, size_t len)
{
  char *dst = dst0;
  volatile WORD *d;
  const WORD *s;
  unsigned int a, b, c, e, f, left, right;

  if (LOW_BITS (dst, 1))
    {
      BYTE_AT (dst, src, 0);
      dst++;
      src++;
      len--;
    }
  if (LOW_BITS (dst, 2))
    {
      if (LOW_BITS (src, 1))
	{
	  BYTE_AT (dst, src, 0);
	  BYTE_AT (dst, src, 1);
	}
      else
	HALF_AT (dst, src);
      dst += 2;
      src += 2;
      len -= 2;
    }
  left = LOW_BITS (src, 3) << 3;
  if (left == 0)
    {
      copy_even (dst, src, len);
      return dst0;
    }

  right = 32 - left;
  d = (volatile WORD *)dst;
  s = (const WORD *)(src - LOW_BITS (src, 3));
  a = *s++;
  while (len >= 16)
    {
      b = s[0];
      c = s[1];
      e = s[2];
      f = s[3];
      d[0] = MERGE (a, b);
      d[1] = MERGE (b, c);
      d[2] = MERGE (c, e);
      d[3] = MERGE (e, f);
      a = f;
      s += 4;
      d += 4;
      len -= 16;
    }
  while (len >= 4)
    {
      b = *s++;
      *d++ = MERGE (a, b);
      a = b;
      len -= 4;
    }
  src = (const char *)s - 4 + (left >> 3);
  if (len >= 2 && !LOW_BITS (src, 1))
    {
      HALF_AT (d, src);
      if (len & 1)
	BYTE_AT (d, src, 2);
    }
  else
    {
      if (len > 0)
	BYTE_AT (d, src, 0);
      if (len > 1)
	BYTE_AT (d, src, 1);
      if (len > 2)
	BYTE_AT (d, src, 2);
    }
  return dst0;
}

static __inline__ void *
__inhibit_loop_to_libcall
copy_up (void *dst0, const void *src0, size_t len)
{
  char *dst = (char *)dst0;
  const char *src = (const char *)src0;

  if (!ODD (dst, src, 3))
    {
      copy_even (dst, src, len);
      return dst0;
    }
  if (len >= SMALLEST)
    return copy_odd (dst, src, len);
  if (!ODD (dst, src, 1))
    for (; len >= 2; len -= 2)
      {
	HALF_AT (dst, src);
	dst += 2;
	src += 2;
      }
  for (; len > 0; len--)
    {
      BYTE_AT (dst, src, 0);
      dst++;
      src++;
    }
  return dst0;
}

static __attribute__ ((__noinline__, __unused__)) void *
__inhibit_loop_to_libcall
copy_down (char *dst0, const char *src, size_t len)
{
  char *dst = dst0 + len;

  src += len;
  if (len >= SMALLEST)
    {
      volatile WORD *d;
      const WORD *s;
      unsigned int a, b, c, e, f, left, right;

      if (LOW_BITS (dst, 1))
	{
	  dst--;
	  src--;
	  len--;
	  BYTE_AT (dst, src, 0);
	}
      if (LOW_BITS (dst, 2))
	{
	  dst -= 2;
	  src -= 2;
	  len -= 2;
	  if (LOW_BITS (src, 1))
	    {
	      BYTE_AT (dst, src, 1);
	      BYTE_AT (dst, src, 0);
	    }
	  else
	    HALF_AT (dst, src);
	}
      d = (volatile WORD *)dst;
      left = LOW_BITS (src, 3) << 3;
      if (left == 0)
	{
	  s = (const WORD *)src;
	  if (len >= 64 && LOW_BITS (d, 4) == LOW_BITS (s, 4))
	    {
	      volatile DBL *dd;
	      const DBL *ds;
	      double w, x, y, z;

	      if (LOW_BITS (d, 4))
		{
		  *--d = *--s;
		  len -= 4;
		}
	      dd = (volatile DBL *)d;
	      ds = (const DBL *)s;
	      do
		{
		  ds -= 4;
		  dd -= 4;
		  w = ds[0];
		  x = ds[1];
		  y = ds[2];
		  z = ds[3];
		  dd[0] = w;
		  dd[1] = x;
		  dd[2] = y;
		  dd[3] = z;
		  len -= 32;
		}
	      while (len >= 32);
	      d = (volatile WORD *)dd;
	      s = (const WORD *)ds;
	    }
	  while (len >= 16)
	    {
	      s -= 4;
	      d -= 4;
	      a = s[0];
	      b = s[1];
	      c = s[2];
	      e = s[3];
	      d[0] = a;
	      d[1] = b;
	      d[2] = c;
	      d[3] = e;
	      len -= 16;
	    }
	  while (len >= 4)
	    {
	      *--d = *--s;
	      len -= 4;
	    }
	  src = (const char *)s;
	}
      else
	{
	  right = 32 - left;
	  s = (const WORD *)(src - LOW_BITS (src, 3));
	  a = *s;
	  while (len >= 16)
	    {
	      s -= 4;
	      d -= 4;
	      b = s[3];
	      c = s[2];
	      e = s[1];
	      f = s[0];
	      d[0] = MERGE (f, e);
	      d[1] = MERGE (e, c);
	      d[2] = MERGE (c, b);
	      d[3] = MERGE (b, a);
	      a = f;
	      len -= 16;
	    }
	  while (len >= 4)
	    {
	      b = *--s;
	      *--d = MERGE (b, a);
	      a = b;
	      len -= 4;
	    }
	  src = (const char *)s + (left >> 3);
	}
      dst = (char *)d;
    }

  if (!ODD (dst, src, 1))
    for (; len >= 2; len -= 2)
      {
	dst -= 2;
	src -= 2;
	HALF_AT (dst, src);
      }
  for (; len > 0; len--)
    {
      dst--;
      src--;
      BYTE_AT (dst, src, 0);
    }
  return dst0;
}
