#!/bin/sh
export PATH=/gg/bin:$PATH
G=/mnt/d/tmp/gcctest
P=/mnt/d/tmp/WarpOS_Ports/pthreads
V=/mnt/d/tmp/wosstart
L=/gg/ppc-warpos/lib
NL=/gg/ppc-warpos/newlib/lib
LD=/home/dennis/bu-ppc-install/bin/ppc-warpos-ld

echo "##### 1. compile the test #####"
ppc-morphos-gcc --specs=warpup -O2 -D_POSIX_THREADS -I$P -c $G/pthtest.c -o $G/pthtest.o 2>$G/pt.log
echo "  compile exit: $?   errors: $(grep -c 'error:' $G/pt.log)"
grep -E "error:" $G/pt.log | head -6 | sed 's/^/    /'
printf "  warnings: %s\n" "$(grep -ci 'warning' $G/pt.log)"
grep -i "warning" $G/pt.log | sed 's/.*[Ww]arning: //' | sort -u | head -5 | sed 's/^/    /'
printf "  object: %s bytes\n" "$(stat -c%s $G/pthtest.o 2>/dev/null)"

echo
echo "##### 2. link against the NEW libpthread.a #####"
rm -f $G/pthtest.exe
$LD -s -o $G/pthtest.exe $V/wosstart68k.o $L/startupwos.o $G/pthtest.o \
   $P/libpthread.a -L$NL -L$L \
   -lgccwos -lm -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
   > $G/pt.out 2> $G/pt.trace
echo "  ld exit: $?   size: $(stat -c%s $G/pthtest.exe 2>/dev/null)"
printf "  undefined references: %s\n" "$(grep -c 'undefined reference' $G/pt.trace)"
grep -oE "undefined reference to [^ ]*" $G/pt.trace | sort -u | head -10 | sed 's/^/    /'
printf "  other hard errors: %s\n" \
  "$(grep -cE 'final link failed|out of range|no equivalent' $G/pt.trace)"
grep -E "final link failed|out of range|no equivalent" $G/pt.trace | sort -u | head -4 | sed 's/^/    /'

echo
echo "##### 3. which libpthread members got pulled in? #####"
$LD -Map $G/pt.map -o /tmp/pt2.exe $V/wosstart68k.o $L/startupwos.o $G/pthtest.o \
   $P/libpthread.a -L$NL -L$L -lgccwos -lm -lglosswos -lcwos -lglosswos -lgccwos \
   $L/end.o > /dev/null 2>&1
grep -oE "libpthread\.a\([a-z0-9_.]*\)" $G/pt.map 2>/dev/null | sort -u | sed 's/^/    /'
echo "  --- is the .init entry in the image? ---"
grep -n "_pthread_init_entry\|_Init_Func" $G/pt.map 2>/dev/null | head -4 | sed 's/^/    /'

echo
echo "##### 4. deliver #####"
if [ -s $G/pthtest.exe ]; then
  cp $G/pthtest.exe /mnt/d/Downloads/pthtest_warpos.exe
  ls -l /mnt/d/Downloads/pthtest_warpos.exe | awk '{printf "  %-40s %s bytes\n", $9, $5}'
fi
