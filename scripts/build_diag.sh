#!/bin/sh
export PATH=/gg/bin:$PATH
D=/mnt/d/tmp/diagtest
NB=/mnt/d/tmp/newlib-rel-build
LB=/mnt/d/tmp/libgloss-rel-build
V=/mnt/d/tmp/wosstart
O=/mnt/d/tmp/hellotest
LD=/home/dennis/bu-ppc-install/bin/ppc-warpos-ld

echo "##### compile #####"
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -c $D/diag.c -o $D/diag.o 2>$D/d.err
echo "exit: $?"
grep -vE "^$" $D/d.err | head -5
echo "--- relocation types ---"
ppc-morphos-readelf -r $D/diag.o 2>/dev/null | awk '/^0/{print $3}' | sort | uniq -c | tr '\n' ' '
echo
echo "--- does it reference __stdout and write? ---"
ppc-morphos-nm $D/diag.o 2>/dev/null | grep " U " | awk '{print $2}' | tr '\n' ' '
echo

echo
echo "##### where is __stdout defined? #####"
ppc-morphos-nm -A $LB/libglosswos.a 2>/dev/null | grep -E " [BDT] __stdout$" | head -2

echo
echo "##### link #####"
rm -f $D/diag.exe
$LD -Map $D/diag.map -o $D/diag.exe \
   $V/wosstart68k.o $O/startupwos.o $D/diag.o \
   -L$NB -L$LB -L/gg/ppc-warpos/lib \
   -lgccwos -lm -lglosswos -lc -lglosswos -lgccwos \
   /gg/ppc-warpos/lib/end.o > $D/d.out 2> $D/d.trace
echo "ld exit: $?"
ls -la $D/diag.exe 2>&1 | head -1
file -b $D/diag.exe 2>&1
grep -n "Section has" $D/d.trace
echo "--- errors ---"
grep -cE "no equivalent|out of range|final link failed" $D/d.trace

echo
echo "##### is my .init entry actually in the list, and aligned? #####"
awk '/^ \.init/{f=1} f&&c<10{print "  " $0; c++}' $D/diag.map
echo "--- the diag entry ---"
grep -n "__diag_init\|diag\.o" $D/diag.map | head -5
