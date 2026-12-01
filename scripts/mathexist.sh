#!/bin/sh
export PATH=/gg/bin:$PATH
NL=/gg/ppc-warpos/newlib/lib
L=/gg/ppc-warpos/lib
W=/mnt/d/tmp/mathexist
mkdir -p $W

: > $W/syms.txt
for a in $NL/libcwos.a $NL/libglosswos.a $NL/libm.a $L/libgccwos.a; do
  [ -f "$a" ] && ppc-morphos-nm "$a" 2>/dev/null | awk '$2=="T"||$2=="W"{print $3}' >> $W/syms.txt
done
sort -u $W/syms.txt -o $W/syms.txt

echo "##### do the functions behind the 43 lost macros actually exist? #####"
present=0; absent=0
for f in acosl asinl atan2l atanl ceill coshl cosl expl fabsl finite finitef \
         floorl fmodl frexpl hypotf hypotl isinf isinff isnan isnanf ldexpl \
         log10l logl modfl powl sincos sincosf sincosl sinhl sinl sqrtl \
         strtold tanhl tanl; do
  if grep -qx "$f" $W/syms.txt; then
    printf "  %-10s yes\n" "$f"; present=$((present+1))
  else
    printf "  %-10s NO\n" "$f"; absent=$((absent+1))
  fi
done
printf "\n  present: %s   absent: %s\n" "$present" "$absent"

echo
echo "##### do they COMPILE and LINK in a real program? #####"
cat > $W/m.c <<'EOF'
#include <math.h>
#include <stdlib.h>
long double probe (long double x)
{
  return acosl (x) + sinl (x) + sqrtl (x) + powl (x, 2.0L) + strtold ("1.0", 0);
}
int cls (double d) { return isnan (d) + isinf (d) + finite (d); }
EOF
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -c $W/m.c -o $W/m.o 2>$W/m.err
echo "  compile exit: $?"
grep -E "error:|warning: implicit" $W/m.err | head -6 | sed 's/^/    /'
echo "  --- undefined references it leaves ---"
ppc-morphos-nm $W/m.o 2>/dev/null | awk '$1=="U"{print "    " $2}' | head -12
