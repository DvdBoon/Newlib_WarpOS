#!/bin/sh
export PATH=/gg/bin:$PATH
G=/mnt/d/tmp/gcctest
V=/mnt/d/tmp/wosstart
S=/mnt/d/tmp/hellotest
LD=/home/dennis/bu-ppc-install/bin/ppc-warpos-ld
SPEC="-L/gg/ppc-warpos/newlib/lib -L/gg/ppc-warpos/lib"
LIBS="-lgccwos -lm -lglosswos -lcwos -lglosswos -lgccwos"

echo "##### compile #####"
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -c $G/tmoc.c -o $G/tmoc.o 2>&1 | head -6
echo "  exit: $?   object: $(stat -c%s $G/tmoc.o 2>/dev/null) bytes"
echo "  externals:"
ppc-morphos-nm $G/tmoc.o | grep ' U ' | awk '{print $2}' | tr '\n' ' ' | sed 's/^/    /'
echo

echo
echo "##### link #####"
rm -f $G/tmoc.exe
$LD -s -o $G/tmoc.exe $V/wosstart68k.o $S/startupwos.o $G/tmoc.o $SPEC $LIBS \
   /gg/ppc-warpos/lib/end.o > $G/tmoc.out 2> $G/tmoc.trace
echo "  ld exit: $?   size: $(stat -c%s $G/tmoc.exe 2>/dev/null)"
printf "  hard errors: %s\n" "$(grep -cE 'no equivalent|out of range|final link failed|undefined reference' $G/tmoc.trace)"
grep -oE "undefined reference to [^ ]+" $G/tmoc.trace | sort -u | head | sed 's/^/    /'

cp $G/tmoc.exe /mnt/d/Downloads/tmo_warpos.exe 2>/dev/null
ls -l /mnt/d/Downloads/tmo_warpos.exe 2>/dev/null | sed 's/^/  /'
