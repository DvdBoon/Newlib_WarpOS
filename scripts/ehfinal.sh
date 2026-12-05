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
g++ -O2 -std=c++17 -o /tmp/throw_host $G/throwtest.cpp 2>/dev/null
/tmp/throw_host | sed 's/^/  /'
echo "  host exit code: $?"

echo
echo "##### 2. rebuild for WarpOS #####"
ppc-morphos-g++ --specs=warpup -O2 -mrelocatable -std=c++17 \
  -c $G/throwtest.cpp -o $G/throwtest.o > $G/th.log 2>&1
echo "  compile exit: $?   errors: $(grep -c 'error:' $G/th.log)"
grep "error:" $G/th.log | head -3 | sed 's/^/    /'

echo
echo "##### 3. link #####"
rm -f $G/throwtest.exe
$LD -s -o $G/throwtest.exe $V/wosstart68k.o $H/startupwos.o $G/throwtest.o \
   $SPEC $CXXLIBS $L/end.o > $G/th.out 2> $G/th.trace
echo "  ld exit: $?   size: $(stat -c%s $G/throwtest.exe 2>/dev/null)"
printf "  zeroed relocations: %s   hard errors: %s\n" \
  "$(grep -c 'zeroing .* reloc against discarded' $G/th.trace)" \
  "$(grep -cE 'no equivalent|out of range|final link failed|undefined reference' $G/th.trace)"

echo
echo "##### 4. deliver #####"
cp $G/throwtest.exe /mnt/d/Downloads/throwtest_warpos.exe
ls -l /mnt/d/Downloads/throwtest_warpos.exe /mnt/d/Downloads/hello_warpos.exe \
      /mnt/d/Downloads/cxxtest_warpos.exe /mnt/d/Downloads/needgcc_warpos.exe 2>/dev/null \
  | awk '{printf "  %-34s %s bytes\n", $9, $5}'
