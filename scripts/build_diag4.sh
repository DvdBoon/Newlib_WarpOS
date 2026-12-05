#!/bin/sh
export PATH=/gg/bin:$PATH
D=/mnt/d/tmp/diagtest
NB=/mnt/d/tmp/newlib-rel-build
LB=/mnt/d/tmp/libgloss-rel-build
V=/mnt/d/tmp/wosstart
O=/mnt/d/tmp/hellotest
LD=/home/dennis/bu-ppc-install/bin/ppc-warpos-ld

ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -c $D/diag4.c -o $D/diag4.o 2>&1 \
  | grep -vE "section attributes" | head -3
echo "compile exit: $?"
echo "calls: $(ppc-morphos-nm $D/diag4.o 2>/dev/null | grep ' U ' | awk '{print $2}' | tr '\n' ' ')"

rm -f $D/diag4.exe
$LD -o $D/diag4.exe \
   $V/wosstart68k.o $O/startupwos.o $D/diag4.o \
   -L$NB -L$LB -L/gg/ppc-warpos/lib \
   -lgccwos -lm -lglosswos -lc -lglosswos -lgccwos \
   /gg/ppc-warpos/lib/end.o > $D/d4.out 2> $D/d4.trace
echo "link exit: $?"
ls -la $D/diag4.exe 2>&1 | head -1
echo "link errors: $(grep -cE 'no equivalent|out of range|final link failed' $D/d4.trace)"

cp $D/diag4.exe /mnt/d/Downloads/diag4_warpos.exe
echo "copied to D:\\Downloads\\diag4_warpos.exe"
