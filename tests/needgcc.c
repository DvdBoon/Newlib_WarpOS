/* Deliberately pulls in libgcc helpers: 64-bit divide and modulo, a
   double-to-long long conversion, and a float compare.  None of these
   have PPC instructions, so gcc emits calls to __divdi3 and friends. */

#include <stdio.h>

long long  a = 123456789012345LL;
long long  b = 987654321LL;
double     d = 3.14159265358979;

int
main (void)
{
  long long q = a / b;
  long long r = a % b;
  long long t = (long long) (d * 1e12);
  unsigned long long u = (unsigned long long) a / (unsigned long long) b;

  printf ("q=%lld r=%lld t=%lld u=%llu\n", q, r, t, u);
  return (int) (q + r + t + u);
}
