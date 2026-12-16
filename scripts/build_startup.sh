#!/bin/sh
export PATH=/gg/bin:$PATH
G=/mnt/d/tmp/Newlib_WarpOS-git
NB=/mnt/d/tmp/newlib-rel-build
LB=/mnt/d/tmp/libgloss-rel-build
V=/mnt/d/tmp/wosstart
O=/mnt/d/tmp/hellotest
LD=/home/dennis/bu-ppc-install/bin/ppc-amigaos-ld
mkdir -p $O

echo "##### compile startupwos.c with -mrelocatable #####"
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable \
  -c $G/startup/startupwos.c -o $O/startupwos.o 2>$O/su.err
echo "exit: $?"
head -6 $O/su.err

echo
echo "##### how does it compare to the prebuilt? #####"
for f in $O/startupwos.o /gg/ppc-warpos/lib/startupwos.o; do
  printf "%-46s HA=%-4s LO=%-4s  %s bytes\n" "$f" \
    "$(ppc-morphos-readelf -r $f 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
    "$(ppc-morphos-readelf -r $f 2>/dev/null | grep -c R_PPC_ADDR16_LO)" \
    "$(stat -c%s $f 2>/dev/null)"
done
echo "--- types in the new one ---"
ppc-morphos-readelf -r $O/startupwos.o 2>/dev/null | awk '/^0/{print $3}' | sort | uniq -c | tr '\n' ' '
echo
echo "--- does it define the same key symbols? ---"
for s in __start _exit callfuncs __initlist __exitlist; do
  a=$(ppc-morphos-nm $O/startupwos.o 2>/dev/null | grep -cE " T $s\$")
  b=$(ppc-morphos-nm /gg/ppc-warpos/lib/startupwos.o 2>/dev/null | grep -cE " T $s\$")
  printf "  %-12s new=%s prebuilt=%s\n" "$s" "$a" "$b"
done

echo
echo "########## LINK hello, WITHOUT libgccwos ##########"
rm -f $O/hello_a.exe
$LD -o $O/hello_a.exe \
   $V/wosstart68k.o $O/startupwos.o $O/hello.o \
   -L$NB -L$LB -lc -lglosswos -lm -lc \
   /gg/ppc-warpos/lib/end.o \
   > $O/ha.out 2> $O/ha.trace
echo "ld exit: $?"
ls -la $O/hello_a.exe 2>&1 | head -1
grep -n "Section has" $O/ha.trace
echo "--- errors ---"
grep -o "no equivalent for ELF reloc [A-Za-z0-9_]* (type [0-9]*)" $O/ha.trace | sort | uniq -c
grep -E "out of range|undefined|target_sec==UND|final link failed|Base symbol" $O/ha.trace | head -5

echo
echo "########## LINK hello, WITH the prebuilt libgccwos ##########"
rm -f $O/hello_b.exe
$LD -o $O/hello_b.exe \
   $V/wosstart68k.o $O/startupwos.o $O/hello.o \
   -L$NB -L$LB -L/gg/ppc-warpos/lib -lc -lglosswos -lm -lgccwos -lc \
   /gg/ppc-warpos/lib/end.o \
   > $O/hb.out 2> $O/hb.trace
echo "ld exit: $?"
ls -la $O/hello_b.exe 2>&1 | head -1
grep -o "no equivalent for ELF reloc [A-Za-z0-9_]* (type [0-9]*)" $O/hb.trace | sort | uniq -c
