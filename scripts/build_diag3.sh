#!/bin/sh
export PATH=/gg/bin:$PATH
D=/mnt/d/tmp/diagtest
NB=/mnt/d/tmp/newlib-rel-build
LB=/mnt/d/tmp/libgloss-rel-build
V=/mnt/d/tmp/wosstart
O=/mnt/d/tmp/hellotest
LD=/home/dennis/bu-ppc-install/bin/ppc-warpos-ld

echo "##### compile and link diag3 #####"
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -c $D/diag3.c -o $D/diag3.o 2>$D/d3.err
echo "compile exit: $?"
grep -vE "^$|section attributes" $D/d3.err | head -4
echo "--- calls ---"
ppc-morphos-nm $D/diag3.o 2>/dev/null | grep " U " | awk '{print $2}' | tr '\n' ' '
echo

rm -f $D/diag3.exe
$LD -Map $D/diag3.map -o $D/diag3.exe \
   $V/wosstart68k.o $O/startupwos.o $D/diag3.o \
   -L$NB -L$LB -L/gg/ppc-warpos/lib \
   -lgccwos -lm -lglosswos -lc -lglosswos -lgccwos \
   /gg/ppc-warpos/lib/end.o > $D/d3.out 2> $D/d3.trace
echo "link exit: $?"
ls -la $D/diag3.exe 2>&1 | head -1
grep -cE "no equivalent|out of range|final link failed" $D/d3.trace

echo
echo "##### where did diag3's .rodata literal land? #####"
grep -nE "\.rodata.*diag3|\.text.*diag3" $D/diag3.map | head -5
echo "--- is .rodata inside the .text output section? ---"
awk '/^\.text/{f=1} f&&/rodata/{print "  " $0} f&&/^\.data/{exit}' $D/diag3.map | head -6

echo
echo "##### how many relocations does diag3.o have into .rodata? #####"
ppc-morphos-readelf -r $D/diag3.o 2>/dev/null | grep -E "rodata|\.LC" | head -6
