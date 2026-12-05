#!/bin/sh
export PATH=/gg/bin:$PATH
NB=/mnt/d/tmp/newlib-rel-build
LB=/mnt/d/tmp/libgloss-rel-build
V=/mnt/d/tmp/wosstart
O=/mnt/d/tmp/hellotest
G=/mnt/d/tmp/gcctest
LD=/home/dennis/bu-ppc-install/bin/ppc-warpos-ld

echo "##### compile a program that needs libgcc helpers #####"
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -c $G/needgcc.c -o $G/needgcc.o 2>&1 | head -3
echo "exit: $?"
echo "--- undefined symbols it needs ---"
ppc-morphos-nm $G/needgcc.o 2>/dev/null | grep " U " | awk '{print $2}' | tr '\n' ' '
echo

echo
echo "##### which of those does libgccwos.a define? #####"
for s in $(ppc-morphos-nm $G/needgcc.o 2>/dev/null | grep " U " | awk '{print $2}'); do
  n=$(ppc-morphos-nm /gg/ppc-warpos/lib/libgccwos.a 2>/dev/null | grep -cE " T $s\$")
  [ "$n" != "0" ] && printf "  libgccwos.a defines %s\n" "$s"
done

echo
echo "##### THE LINK #####"
rm -f $G/needgcc.exe
$LD -o $G/needgcc.exe \
   $V/wosstart68k.o $O/startupwos.o $G/needgcc.o \
   -L$NB -L$LB -L/gg/ppc-warpos/lib \
   -lgccwos -lm -lglosswos -lc -lglosswos -lgccwos \
   /gg/ppc-warpos/lib/end.o \
   > $G/ng.out 2> $G/ng.trace
echo "ld exit: $?"
ls -la $G/needgcc.exe 2>&1 | head -1
echo "--- errors ---"
grep -o "no equivalent for ELF reloc [A-Za-z0-9_]* (type [0-9]*)" $G/ng.trace | sort | uniq -c
grep -E "undefined reference|out of range|final link failed" $G/ng.trace | head -4

echo
echo "##### which libgcc members carry hi/lo pairs? #####"
T=/tmp/lgc; rm -rf $T; mkdir -p $T; cd $T
ppc-morphos-ar x /gg/ppc-warpos/lib/libgccwos.a 2>/dev/null
n=0
for f in *.o; do
  h=$(ppc-morphos-readelf -r "$f" 2>/dev/null | grep -c R_PPC_ADDR16_HA)
  if [ "$h" != "0" ]; then n=$((n+1)); printf "  %-26s HA=%s\n" "$f" "$h"; fi
done | head -20
printf "members with hi/lo: %s of %s\n" \
  "$(for f in *.o; do ppc-morphos-readelf -r "$f" 2>/dev/null | grep -q R_PPC_ADDR16_HA && echo x; done | wc -l)" \
  "$(ls *.o | wc -l)"
