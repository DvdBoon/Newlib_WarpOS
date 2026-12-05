#!/bin/sh
export PATH=/gg/bin:$PATH
M=/mnt/d/tmp/minimal
V=/mnt/d/tmp/wosstart
LD=/home/dennis/bu-ppc-install/bin/ppc-warpos-ld
cd $M || exit 1

echo "##### compile: plain, then -mrelocatable #####"
ppc-morphos-gcc --specs=warpup -O2 -nostdlib -c min.c -o min_plain.o 2>&1; echo "plain: $?"
ppc-morphos-gcc --specs=warpup -O2 -nostdlib -mrelocatable -c min.c -o min_rel.o 2>&1; echo "rel:   $?"
ls -la min_plain.o min_rel.o 2>&1

echo
echo "##### relocation types: PLAIN #####"
ppc-morphos-readelf -r min_plain.o 2>/dev/null | awk '/^0/{print $3}' | sort | uniq -c | sort -rn

echo
echo "##### relocation types: -mrelocatable #####"
ppc-morphos-readelf -r min_rel.o 2>/dev/null | awk '/^0/{print $3}' | sort | uniq -c | sort -rn

echo
echo "##### sections in the -mrelocatable object #####"
ppc-morphos-readelf -S min_rel.o 2>/dev/null | awk '/\[ *[0-9]+\]/{print $2}' | tr '\n' ' '
echo

echo
echo "##### relocation types in the amiga stub (for completeness) #####"
file -b $V/wosstart68k.o

echo
echo "##### LINK ATTEMPT: wosstart68k.o + min_rel.o, nothing else #####"
$LD -o $M/min.exe $V/wosstart68k.o $M/min_rel.o >$M/min.stdout 2>$M/min.trace
echo "ld exit: $?"
ls -la $M/min.exe 2>&1
file -b $M/min.exe 2>&1

echo
echo "##### per-hunk relocation counts #####"
grep -n "Section has" $M/min.trace

echo
echo "##### errors in the trace #####"
grep -nE "unsupported reloc|not supported|out of range|out-of-range|Base symbol|dangerous|Error|error" $M/min.trace | head -20
