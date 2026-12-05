#!/bin/sh
export PATH=/gg/bin:$PATH
G=/mnt/d/tmp/gcctest
V=/mnt/d/tmp/wosstart
H=/mnt/d/tmp/hellotest
L=/gg/ppc-warpos/lib
NL=/gg/ppc-warpos/newlib/lib
LD=/home/dennis/bu-ppc-install/bin/ppc-warpos-ld
SPEC="-L$NL -L$L"
CXXLIBS="-lstdc++ -lsupc++ -lgccwos -lm -lglosswos -lcwos -lglosswos -lgccwos"

echo "##### 1. what it does on this host #####"
g++ -O2 -o /tmp/fb2_host $G/fbtest2.cpp 2>/dev/null && (cd /tmp && sed 's|PROGDIR:|/tmp/|' /dev/null; /tmp/fb2_host 2>&1 | sed 's/^/  /')
echo "  (host uses the same literal path, so its fopen may fail - the WarpOS run is what matters)"

echo
echo "##### 2. compile for WarpOS #####"
ppc-morphos-g++ --specs=warpup -O2 -mrelocatable -std=c++17 \
  -c $G/fbtest2.cpp -o $G/fbtest2.o > $G/fb2.log 2>&1
echo "  compile exit: $?   errors: $(grep -c 'error:' $G/fb2.log)"
grep -E "error:|warning:" $G/fb2.log | head -5 | sed 's/^/    /'

echo
echo "##### 3. link #####"
rm -f $G/fbtest2.exe
$LD -s -o $G/fbtest2.exe $V/wosstart68k.o $H/startupwos.o $G/fbtest2.o \
   $SPEC $CXXLIBS $L/end.o > $G/fb2.out 2> $G/fb2.trace
echo "  ld exit: $?   size: $(stat -c%s $G/fbtest2.exe 2>/dev/null)"
printf "  hard errors: %s\n" \
  "$(grep -cE 'undefined reference|final link failed|out of range|no equivalent' $G/fb2.trace)"
grep -E "undefined reference|final link failed" $G/fb2.trace | sort -u | head -3 | sed 's/^/    /'
echo "  --- is ioctl.o in the link? ---"
grep -c "Indirect section from bfd ioctl.o" $G/fb2.trace | sed 's/^/    trace lines: /'

echo
echo "##### 4. deliver, under the name the program expects nothing from #####"
if [ -s $G/fbtest2.exe ]; then
  cp $G/fbtest2.exe /mnt/d/Downloads/fbtest2_warpos.exe
  ls -l /mnt/d/Downloads/fbtest2_warpos.exe | awk '{printf "  %-40s %s bytes\n", $9, $5}'
fi
echo "  NOTE: it writes PROGDIR:fbprobe.dat (1234 bytes) next to itself."
