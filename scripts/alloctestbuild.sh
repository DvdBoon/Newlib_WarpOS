#!/bin/sh
# Build and link alloctest against the PATCHED archive with ppc-amigaos-ld.
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rl-build
B=/mnt/d/tmp/libgloss-ll-build
V=/mnt/d/tmp/wosstart
L=/gg/ppc-warpos/lib
NL=/gg/ppc-warpos/newlib/lib
LD=/home/dennis/bu-ppc-install/bin/ppc-amigaos-ld
K=/mnt/d/tmp/threefix
P=$K/patchlib
T=/mnt/d/tmp/gcctest

[ -s $P/libglosswos.a ] || { echo "no patched archive -- run threebuild.sh"; exit 1; }

cd $B || exit 1
INC="-I. -I$S/libgloss -I$NB/targ-include -I$S/newlib/libc/include"

echo "##### compile the probe #####"
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -Wall -Wextra $INC \
  -c $T/alloctest.c -o $K/alloctest.o > $K/c.log 2>&1
printf "  exit %s  %s b  errors %s  warnings %s\n" "$?" \
  "$([ -f $K/alloctest.o ] && stat -c%s $K/alloctest.o || echo NONE)" \
  "$(grep -c 'error:' $K/c.log)" "$(grep -c 'warning:' $K/c.log)"
grep -E 'error:|warning:' $K/c.log | head -8 | sed 's/^/    /'
[ -f $K/alloctest.o ] || exit 1

echo
echo "##### link with ppc-amigaos-ld, patched -L FIRST #####"
$LD -s -o $K/alloctest.exe $V/wosstart68k.o $L/startupwos.o $K/alloctest.o \
   -L$P -L$NL -L$L -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
   -y malloc -y realloc -y memalign -y __memamiga_avail \
   > $K/l.out 2> $K/l.err
printf "  ld exit %s   %s b\n" "$?" \
  "$([ -f $K/alloctest.exe ] && stat -c%s $K/alloctest.exe || echo NONE)"
echo "  which archive supplied each:"
grep -E "definition of (malloc|realloc|memalign|__memamiga_avail)" \
  $K/l.err $K/l.out 2>/dev/null | sed 's|.*/ppc-amigaos-ld: ||' | sed 's/^/    /'

echo
echo "##### PROOF the patched archive is the one used #####"
$LD -s -o $K/alloctest_inst.exe $V/wosstart68k.o $L/startupwos.o $K/alloctest.o \
   -L$NL -L$L -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
   > /dev/null 2>&1
if [ ! -s $K/alloctest_inst.exe ]; then
  echo "    the control link FAILED, which is itself the proof:"
  echo "    __memamiga_avail does not exist in the installed archive yet."
elif cmp -s $K/alloctest.exe $K/alloctest_inst.exe; then
  echo "    IDENTICAL -- the -L override did nothing. STOP, do not deliver."
  exit 1
else
  printf "    differ by %s bytes of %s\n" \
    "$(cmp -l $K/alloctest.exe $K/alloctest_inst.exe 2>/dev/null | wc -l)" \
    "$(stat -c%s $K/alloctest.exe)"
fi
printf "  elf2exe mentions in all logs: %s\n" \
  "$(grep -ci elf2exe $K/*.log $K/l.out $K/l.err 2>/dev/null | awk -F: '{s+=$2} END{print s+0}')"

cp $K/alloctest.exe /mnt/d/Downloads/alloctest.exe && \
  printf "\nDELIVERED  D:\\\\Downloads\\\\alloctest.exe  (%s b)\n" \
    "$(stat -c%s /mnt/d/Downloads/alloctest.exe)"
echo DONE
