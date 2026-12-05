#!/bin/sh
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rl-build
LB=/mnt/d/tmp/libgloss-ll-build
OLD=/mnt/d/tmp/libgloss-rel-build
G=/mnt/d/tmp/gcctest
V=/mnt/d/tmp/wosstart
O=/mnt/d/tmp/hellotest
B=/mnt/d/tmp/libgcc-rel-build
LD=/home/dennis/bu-ppc-install/bin/ppc-warpos-ld
I=$S/newlib/libc/include

echo "##### 1. what the old libgloss dir had that the new one lacks #####"
ls $OLD/*.h $OLD/config.h 2>/dev/null | sed 's/^/  /'
cp $OLD/config.h $LB/ 2>/dev/null && echo "  copied config.h"
for f in $OLD/*.h; do [ -f "$f" ] && cp "$f" $LB/; done
ls $LB/*.h 2>/dev/null | sed 's/^/  now in new dir: /'

echo
echo "##### 2. compile the missing 28 #####"
cd $LB || exit 1
INC="-I. -I$S/libgloss -I$NB/targ-include -I$I"
OK=0; FAIL=0
for o in $(cat $LB/objs2.txt); do
  c=$(echo "$o" | sed 's/\.o$/.c/'); src=$S/libgloss/warpos/$c
  [ -f "$src" ] || continue
  [ -f "$LB/$o" ] && { OK=$((OK+1)); continue; }
  if ppc-morphos-gcc --specs=warpup -O2 -mrelocatable $INC -c "$src" -o "$LB/$o" \
       >/dev/null 2>&1; then OK=$((OK+1)); else FAIL=$((FAIL+1)); echo "  still failing: $c"; fi
done
rm -f $LB/libglosswos.a
ppc-morphos-ar rc $LB/libglosswos.a $LB/*.o 2>/dev/null
ppc-morphos-ranlib $LB/libglosswos.a 2>/dev/null
printf "  ok=%s failed=%s  members=%s  HA=%s LO=%s\n" "$OK" "$FAIL" \
  "$(ppc-morphos-ar t $LB/libglosswos.a 2>/dev/null | wc -l)" \
  "$(ppc-morphos-readelf -r $LB/libglosswos.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $LB/libglosswos.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"

echo
echo "##### 3. relink needgcc #####"
rm -f $G/needgcc3.exe
$LD -o $G/needgcc3.exe \
   $V/wosstart68k.o $O/startupwos.o $G/needgcc.o \
   -L$B -L$NB -L$LB \
   -lgcc -lm -lglosswos -lc -lglosswos -lgcc \
   /gg/ppc-warpos/lib/end.o > $G/ng3.out 2> $G/ng3.trace
echo "  ld exit: $?   size: $(stat -c%s $G/needgcc3.exe 2>/dev/null)"
printf "  hard errors: %s\n" "$(grep -cE 'no equivalent|out of range|final link failed|undefined reference' $G/ng3.trace)"
grep -oE "undefined reference to [^ ]+" $G/ng3.trace | sort -u | head | sed 's/^/    /'

if [ -s $G/needgcc3.exe ]; then
  cp $G/needgcc3.exe /mnt/d/Downloads/needgcc_ll_warpos.exe
  ls -l /mnt/d/Downloads/needgcc_ll_warpos.exe | sed 's/^/  /'
fi
