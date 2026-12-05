#!/bin/sh
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rel-build
LB=/mnt/d/tmp/libgloss-rel-build
V=/mnt/d/tmp/wosstart
O=/mnt/d/tmp/hellotest
LD=/home/dennis/bu-ppc-install/bin/ppc-warpos-ld
mkdir -p $O

echo "##### hello.c #####"
cat $V/../vlinktest/../mos2wos/hello.c 2>/dev/null || cat /home/dennis/mos2wos/hello.c

echo
echo "##### hi/lo in the remaining PREBUILT pieces #####"
for f in /gg/ppc-warpos/lib/startupwos.o /gg/ppc-warpos/lib/end.o \
         /gg/ppc-warpos/lib/libgccwos.a /gg/ppc-warpos/newlib/lib/libm.a; do
  printf "  %-44s HA=%-5s LO=%s\n" "$(basename $f)" \
    "$(ppc-morphos-readelf -r $f 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
    "$(ppc-morphos-readelf -r $f 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
done
printf "  %-44s HA=%-5s LO=%s\n" "NEW libm.a" \
  "$(ppc-morphos-readelf -r $NB/libm.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $NB/libm.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"

echo
echo "##### compile hello.c -mrelocatable #####"
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -c /home/dennis/mos2wos/hello.c -o $O/hello.o 2>&1 | head -3
echo "exit: $?"
ppc-morphos-readelf -r $O/hello.o 2>/dev/null | awk '/^0/{print $3}' | sort | uniq -c

echo
echo "##### THE LINK: new libc + new libgloss + new libm #####"
rm -f $O/hello.exe
$LD -o $O/hello.exe \
   $V/wosstart68k.o /gg/ppc-warpos/lib/startupwos.o $O/hello.o \
   -L$NB -L$LB -L/gg/ppc-warpos/lib \
   -lc -lglosswos -lm -lgccwos -lc \
   /gg/ppc-warpos/lib/end.o \
   > $O/hello.stdout 2> $O/hello.trace
echo "ld exit: $?"
ls -la $O/hello.exe 2>&1 || echo "(no output)"
file -b $O/hello.exe 2>&1

echo
echo "##### per-hunk relocation counts #####"
grep -n "Section has" $O/hello.trace

echo
echo "##### refusals / errors #####"
grep -o "no equivalent for ELF reloc [A-Za-z0-9_]* (type [0-9]*)" $O/hello.trace | sort | uniq -c
grep -E "out of range|Base symbol|unsupported reloc|undefined|final link failed|target_sec==UND" $O/hello.trace | head -8
