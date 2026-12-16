#!/bin/sh
# Build seltest against the PATCHED libglosswos.a, linking with ppc-amigaos-ld.
# NEVER ppc-morphos-gcc for the link: its warpup spec runs elf2exe3 AND emits
# its own -L/gg/ppc-warpos/newlib/lib before %{L*}, so -L$P is silently ignored
# and the binary links the INSTALLED archive.
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rl-build
B=/mnt/d/tmp/libgloss-ll-build
V=/mnt/d/tmp/wosstart
L=/gg/ppc-warpos/lib
NL=/gg/ppc-warpos/newlib/lib
LD=/home/dennis/bu-ppc-install/bin/ppc-amigaos-ld
K=/mnt/d/tmp/selnullfix
P=$K/patchlib
T=/mnt/d/tmp/gcctest

[ -s $P/libglosswos.a ] || { echo "no patched archive -- run selnullbuild.sh first"; exit 1; }

cd $B || exit 1
INC="-I. -I$S/libgloss -I$NB/targ-include -I$S/newlib/libc/include"

echo "##### compile the probe #####"
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -Wall -Wextra $INC \
  -c $T/seltest.c -o $K/seltest.o > $K/c.log 2>&1
printf "  exit %s  %s b  errors %s  warnings %s\n" "$?" \
  "$([ -f $K/seltest.o ] && stat -c%s $K/seltest.o || echo NONE)" \
  "$(grep -c 'error:' $K/c.log)" "$(grep -c 'warning:' $K/c.log)"
grep -E 'error:|warning:' $K/c.log | head -8 | sed 's/^/    /'
[ -f $K/seltest.o ] || exit 1

echo
echo "##### link with ppc-amigaos-ld, patched -L FIRST #####"
$LD -s -o $K/seltest.exe $V/wosstart68k.o $L/startupwos.o $K/seltest.o \
   -L$P -L$NL -L$L -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
   -y select -y usleep > $K/l.out 2> $K/l.err
rc=$?
printf "  ld exit %s   %s b\n" "$rc" \
  "$([ -f $K/seltest.exe ] && stat -c%s $K/seltest.exe || echo NONE)"
[ -s $K/l.err ] && head -8 $K/l.err | sed 's/^/    /'
echo "  which archive supplied select and usleep:"
grep -E "definition of (select|usleep)" $K/l.out | sed 's/^/    /'

echo
echo "##### PROOF the patched archive is the one used #####"
# link again WITHOUT -L$P; the two binaries MUST differ
$LD -s -o $K/seltest_inst.exe $V/wosstart68k.o $L/startupwos.o $K/seltest.o \
   -L$NL -L$L -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
   > /dev/null 2>&1
if cmp -s $K/seltest.exe $K/seltest_inst.exe; then
  echo "    IDENTICAL -- the -L override did NOTHING. STOP, do not deliver."
  exit 1
else
  printf "    differ by %s bytes of %s -- the patched archive is in the binary\n" \
    "$(cmp -l $K/seltest.exe $K/seltest_inst.exe 2>/dev/null | wc -l)" \
    "$(stat -c%s $K/seltest.exe)"
fi

echo
echo "##### no elf2exe anywhere in this build #####"
printf "  mentions of elf2exe in the logs: %s\n" \
  "$(grep -ci elf2exe $K/c.log $K/l.out $K/l.err 2>/dev/null | awk -F: '{s+=$2} END{print s+0}')"

cp $K/seltest.exe /mnt/d/Downloads/seltest.exe && \
  printf "\nDELIVERED  D:\\\\Downloads\\\\seltest.exe  (%s b)\n" \
    "$(stat -c%s /mnt/d/Downloads/seltest.exe)"
echo DONE
