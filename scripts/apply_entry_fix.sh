#!/bin/sh
export PATH=/gg/bin:$PATH
G=/mnt/d/tmp/Newlib_WarpOS-git
V=/mnt/d/tmp/wosstart
O=/mnt/d/tmp/hellotest
NB=/mnt/d/tmp/newlib-rel-build
LB=/mnt/d/tmp/libgloss-rel-build
LD=/home/dennis/bu-ppc-install/bin/ppc-amigaos-ld
VASM=/home/dennis/amiga-gcc/build-Linux-m68k-amigaos/vasm/vasmm68k_mot

echo "##### 1. make _start global in startupwos.c #####"
[ -f $G/startup/startupwos.c.orig4 ] || cp -p $G/startup/startupwos.c $G/startup/startupwos.c.orig4
sed -i 's|\t"\.globl __start\\n"|\t".globl _start\\n"\t\t/* the real entry: fills r7..r9 */\n\t".globl __start\\n"|' \
  $G/startup/startupwos.c
grep -n "globl _start\|globl __start" $G/startup/startupwos.c

echo
echo "##### 2. point the 68k stub at _start #####"
[ -f $V/wosstart68k.s.orig ] || cp -p $V/wosstart68k.s $V/wosstart68k.s.orig
sed -i 's|^\(\s*\)xref\(\s*\)__start$|\1xref\2_start|; s|move\.l  #__start,PP_CODE(sp)|move.l  #_start,PP_CODE(sp)|' \
  $V/wosstart68k.s
grep -nE "xref|PP_CODE\(sp\)" $V/wosstart68k.s | head -6

echo
echo "##### 3. reassemble the stub #####"
$VASM -Fhunk -nosym -o $V/wosstart68k.o $V/wosstart68k.s 2>&1 | tail -4
echo "vasm exit: $?"
ls -la $V/wosstart68k.o

echo
echo "##### 4. recompile the startup #####"
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable \
  -c $G/startup/startupwos.c -o $O/startupwos.o 2>&1 | grep -vE "noreturn" | head -4
printf "HA=%s LO=%s\n" \
  "$(ppc-morphos-readelf -r $O/startupwos.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $O/startupwos.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
echo "--- is _start global now? ---"
ppc-morphos-nm $O/startupwos.o 2>/dev/null | grep -E " [Tt] _start$"

echo
echo "##### 5. relink #####"
rm -f $O/hello3.exe
$LD -Map $O/hello3.map -o $O/hello3.exe \
   $V/wosstart68k.o $O/startupwos.o $O/hello.o \
   -L$NB -L$LB -L/gg/ppc-warpos/lib \
   -lgccwos -lm -lglosswos -lc -lglosswos -lgccwos \
   /gg/ppc-warpos/lib/end.o > $O/h3.out 2> $O/h3.trace
echo "ld exit: $?"
ls -la $O/hello3.exe 2>&1 | head -1
echo "--- which symbol does the stub's reloc now resolve to? ---"
grep -nE "Symbol for this reloc|reloc address=" $O/h3.trace | head -4
grep -n "Section has" $O/h3.trace
echo "--- errors ---"
grep -cE "no equivalent|out of range|final link failed" $O/h3.trace
