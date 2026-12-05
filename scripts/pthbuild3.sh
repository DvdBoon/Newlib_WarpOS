#!/bin/sh
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/WarpOS_Ports/pthreads
G=/mnt/d/tmp/gcctest
V=/mnt/d/tmp/wosstart
L=/gg/ppc-warpos/lib
NL=/gg/ppc-warpos/newlib/lib
LD=/home/dennis/bu-ppc-install/bin/ppc-warpos-ld

echo "##### 1. fix the three trylock sites #####"
python3 -I /mnt/d/tmp/fix_trylock.py || exit 1
grep -n "ret != 0" $S/pthread.c | sed 's/^/    /'

echo
echo "##### 2. rebuild the library #####"
cd $S && rm -f *.o libpthread.a
make > /tmp/pb3.log 2>&1
echo "  make exit: $?"
grep -iE "error" /tmp/pb3.log | head -5 | sed 's/^/    /'
printf "  libpthread.a: %s bytes   HA=%s LO=%s\n" "$(stat -c%s libpthread.a 2>/dev/null)" \
  "$(ppc-morphos-readelf -r libpthread.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r libpthread.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
echo "  --- exported symbols still 84, unchanged? ---"
ppc-morphos-nm libpthread.a 2>/dev/null | awk '$2=="T"{print $3}' | sort -u > /tmp/n3.sym
printf "    count: %s   differences from the shipped set: %s\n" \
  "$(wc -l < /tmp/n3.sym)" "$(comm -3 /tmp/n3.sym /tmp/old.sym 2>/dev/null | wc -l)"

echo
echo "##### 3. relink the test #####"
ppc-morphos-gcc --specs=warpup -O2 -D_POSIX_THREADS -I$S -c $G/pthtest.c -o $G/pthtest.o 2>$G/pt.log
echo "  compile exit: $?   errors: $(grep -c 'error:' $G/pt.log)"
rm -f $G/pthtest.exe
$LD -s -o $G/pthtest.exe $V/wosstart68k.o $L/startupwos.o $G/pthtest.o \
   $S/libpthread.a -L$NL -L$L \
   -lgccwos -lm -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
   > $G/pt.out 2> $G/pt.trace
echo "  ld exit: $?   size: $(stat -c%s $G/pthtest.exe 2>/dev/null)"
printf "  undefined references: %s   hard errors: %s\n" \
  "$(grep -c 'undefined reference' $G/pt.trace)" \
  "$(grep -cE 'final link failed|out of range|no equivalent' $G/pt.trace)"

echo
echo "##### 4. deliver #####"
if [ -s $G/pthtest.exe ]; then
  cp $G/pthtest.exe /mnt/d/Downloads/pthtest_warpos.exe
  ls -l /mnt/d/Downloads/pthtest_warpos.exe | awk '{printf "  %-40s %s bytes\n", $9, $5}'
fi
