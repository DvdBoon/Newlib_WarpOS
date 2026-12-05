#!/bin/sh
export PATH=/gg/bin:$PATH
G=/mnt/d/tmp/gcctest
V=/mnt/d/tmp/wosstart
O=/mnt/d/tmp/hellotest
LD=/home/dennis/bu-ppc-install/bin/ppc-warpos-ld
SPEC="-L/gg/ppc-warpos/newlib/lib -L/gg/ppc-warpos/lib"
CXXLIBS="-lstdc++ -lsupc++ -lgccwos -lm -lglosswos -lcwos -lglosswos -lgccwos"

echo "##### 1. compile #####"
ppc-morphos-g++ --specs=warpup -O2 -mrelocatable -std=c++11 \
  -c $G/tmo.cpp -o $G/tmo.o 2>&1 | head -8
echo "  compile exit: $?   size: $(stat -c%s $G/tmo.o 2>/dev/null)"

echo "  gthr symbols it references:"
ppc-morphos-nm $G/tmo.o | grep ' U ' | grep -oE "__gthread_[a-z_0-9]+" | sort -u | sed 's/^/    /'

echo
echo "##### 2. link, stripped #####"
rm -f $G/tmo.exe
$LD -s -o $G/tmo.exe $V/wosstart68k.o $O/startupwos.o $G/tmo.o \
   $SPEC $CXXLIBS /gg/ppc-warpos/lib/end.o > $G/tmo.out 2> $G/tmo.trace
echo "  ld exit: $?   size: $(stat -c%s $G/tmo.exe 2>/dev/null)"
printf "  hard errors: %s\n" "$(grep -cE 'no equivalent|out of range|final link failed|undefined reference' $G/tmo.trace)"
grep -oE "undefined reference to [^ ]+" $G/tmo.trace | sort -u | head | sed 's/^/    /'

echo
echo "##### 3. what the same source does on this host #####"
g++ -O2 -std=c++11 -pthread -DHOSTTEST -o /tmp/tmo_host $G/tmo.cpp 2>/dev/null \
  && echo "  (host build needs the gthr API, skipping run)" \
  || echo "  host build not possible (gthr symbols are target-only) - expected"

if [ -s $G/tmo.exe ]; then
  cp $G/tmo.exe /mnt/d/Downloads/tmo_warpos.exe
  ls -l /mnt/d/Downloads/tmo_warpos.exe | sed 's/^/  /'
fi
