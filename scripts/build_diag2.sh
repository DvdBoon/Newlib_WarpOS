#!/bin/sh
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
D=/mnt/d/tmp/diagtest
NB=/mnt/d/tmp/newlib-rel-build
LB=/mnt/d/tmp/libgloss-rel-build
V=/mnt/d/tmp/wosstart
O=/mnt/d/tmp/hellotest
LD=/home/dennis/bu-ppc-install/bin/ppc-warpos-ld

echo "##### when does __sinit run?  (the thing I had not read) #####"
grep -rn "define CHECK_INIT" $S/newlib/libc/stdio/local.h | head -3
grep -n -A12 "define CHECK_INIT" $S/newlib/libc/stdio/local.h | head -18
echo "--- does printf use it? ---"
grep -nE "_REENT_SMALL_CHECK_INIT|CHECK_INIT" $S/newlib/libc/stdio/printf.c $S/newlib/libc/stdio/vfprintf.c | head -5

echo
echo "##### compile diag2 #####"
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -c $D/diag2.c -o $D/diag2.o 2>$D/d2.err
echo "exit: $?"
grep -vE "^$|section attributes" $D/d2.err | head -5

echo
echo "##### link #####"
rm -f $D/diag2.exe
$LD -o $D/diag2.exe \
   $V/wosstart68k.o $O/startupwos.o $D/diag2.o \
   -L$NB -L$LB -L/gg/ppc-warpos/lib \
   -lgccwos -lm -lglosswos -lc -lglosswos -lgccwos \
   /gg/ppc-warpos/lib/end.o > $D/d2.out 2> $D/d2.trace
echo "ld exit: $?"
ls -la $D/diag2.exe 2>&1 | head -1
grep -n "Section has" $D/d2.trace
echo "--- errors ---"
grep -cE "no equivalent|out of range|final link failed" $D/d2.trace
