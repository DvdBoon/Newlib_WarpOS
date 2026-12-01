/* Separates "the libgcc 64-bit helpers compute wrong" from "%lld vararg
   retrieval is wrong".  Every printf below passes only 32-bit values.  */

#include <stdio.h>

long long  a = 123456789012345LL;
long long  b = 987654321LL;
double     d = 3.14159265358979;

static void
show (const char *name, long long v)
{
  /* two 32-bit args per call, no 64-bit vararg anywhere */
  printf ("%s hi=%lu lo=%lu\n", name,
          (unsigned long) ((unsigned long long) v >> 32),
          (unsigned long) v);
}

int
main (void)
{
  long long q = a / b;
  long long r = a % b;
  unsigned long long u = (unsigned long long) a / (unsigned long long) b;
  double p = d * 1e12;
  long long t = (long long) p;

  union { double dd; unsigned long w[2]; } bits;

  show ("a", a);
  show ("b", b);
  show ("q", q);
  show ("r", r);
  show ("u", (long long) u);

  bits.dd = d;
  printf ("d  bits hi=%lu lo=%lu\n", bits.w[0], bits.w[1]);
  bits.dd = p;
  printf ("p  bits hi=%lu lo=%lu\n", bits.w[0], bits.w[1]);

  show ("t", t);

  return 0;
}
