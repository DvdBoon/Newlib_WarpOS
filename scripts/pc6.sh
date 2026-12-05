#!/bin/sh
export PATH=/gg/bin:$PATH
G=/mnt/d/tmp/gcctest
V=/mnt/d/tmp/wosstart
H=/mnt/d/tmp/hellotest
LD=/home/dennis/bu-ppc-install/bin/ppc-warpos-ld
SPEC="-L/gg/ppc-warpos/newlib/lib -L/gg/ppc-warpos/lib"
LIBS="-lgccwos -lm -lglosswos -lcwos -lglosswos -lgccwos"
CXXLIBS="-lstdc++ -lsupc++ -lgccwos -lm -lglosswos -lcwos -lglosswos -lgccwos"
END=/gg/ppc-warpos/lib/end.o

echo "##### 1. the C test #####"
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -c $G/pctest.c -o $G/pctest.o > $G/pc.log 2>&1
echo "  compile exit: $?   errors: $(grep -c 'error:' $G/pc.log)"
rm -f $G/pctest.exe
$LD -s -o $G/pctest.exe $V/wosstart68k.o $H/startupwos.o $G/pctest.o $SPEC $LIBS $END \
   > $G/pct.out 2> $G/pct.trace
echo "  ld exit: $?   size: $(stat -c%s $G/pctest.exe 2>/dev/null)"
grep "ppc-warpos-ld:" $G/pct.trace | sort -u | head -5 | sed 's/^/    /'
cp $G/pctest.exe /mnt/d/Downloads/pctest_warpos.exe 2>/dev/null

echo
echo "##### 2. what it should print, built on this host #####"
gcc -O2 -o /tmp/pctest_host $G/pctest.c 2>/dev/null && /tmp/pctest_host | sed 's/^/    /'

echo
echo "##### 3. the std::filesystem test - does pathconf resolve now? #####"
ppc-morphos-g++ --specs=warpup -O2 -mrelocatable -std=c++17 -c $G/fstest.cpp -o $G/fstest.o > $G/fs.log 2>&1
echo "  compile exit: $?   errors: $(grep -c 'error:' $G/fs.log)"
grep "error:" $G/fs.log | head -4 | sed 's/^/    /'
if [ -f $G/fstest.o ]; then
  echo "  pathconf referenced by the object: $(ppc-morphos-nm $G/fstest.o | grep -cE ' U _?pathconf$')"
  rm -f $G/fstest.exe
  $LD -s -o $G/fstest.exe $V/wosstart68k.o $H/startupwos.o $G/fstest.o $SPEC $CXXLIBS $END \
     > $G/fst.out 2> $G/fst.trace
  echo "  ld exit: $?   size: $(stat -c%s $G/fstest.exe 2>/dev/null)"
  printf "  pathconf still undefined: %s\n" "$(grep -c 'undefined reference to .pathconf' $G/fst.trace)"
  echo "  remaining undefined references:"
  grep -oE "undefined reference to \`[^']+'" $G/fst.trace | sort -u | head -12 | sed 's/^/    /'
  grep -E "no equivalent|out of range|final link failed" $G/fst.trace | sort -u | head -4 | sed 's/^/    /'
fi
ls -l /mnt/d/Downloads/pctest_warpos.exe 2>/dev/null | sed 's/^/  /'
