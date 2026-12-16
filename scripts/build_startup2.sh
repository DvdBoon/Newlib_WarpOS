#!/bin/sh
export PATH=/gg/bin:$PATH
G=/mnt/d/tmp/Newlib_WarpOS-git
NB=/mnt/d/tmp/newlib-rel-build
LB=/mnt/d/tmp/libgloss-rel-build
V=/mnt/d/tmp/wosstart
O=/mnt/d/tmp/hellotest
LD=/home/dennis/bu-ppc-install/bin/ppc-amigaos-ld

echo "##### the reworked blocks #####"
sed -n '99,110p' $G/startup/startupwos.c
echo "    ..."
sed -n '176,195p' $G/startup/startupwos.c

echo
echo "##### compile with -mrelocatable #####"
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable \
  -c $G/startup/startupwos.c -o $O/startupwos.o 2>$O/su2.err
echo "exit: $?"
grep -vE "^$" $O/su2.err | head -8

echo
echo "##### result #####"
if [ -f $O/startupwos.o ]; then
  printf "HA=%s LO=%s   %s bytes  (prebuilt: 18/20, 3172 bytes)\n" \
    "$(ppc-morphos-readelf -r $O/startupwos.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
    "$(ppc-morphos-readelf -r $O/startupwos.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)" \
    "$(stat -c%s $O/startupwos.o)"
  echo "--- types ---"
  ppc-morphos-readelf -r $O/startupwos.o 2>/dev/null | awk '/^0/{print $3}' | sort | uniq -c | tr '\n' ' '
  echo
  echo "--- symbols ---"
  ppc-morphos-nm $O/startupwos.o 2>/dev/null | grep -E " [Tt] " | head -8
  echo "--- is the LR read before anything clobbers it? ---"
  ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -S -o /tmp/su.s $G/startup/startupwos.c 2>/dev/null
  awk '/^__start:/{f=1} f&&c<14{print "    " $0; c++}' /tmp/su.s
fi

echo
echo "########## THE LINK ##########"
rm -f $O/hello_c.exe
$LD -o $O/hello_c.exe \
   $V/wosstart68k.o $O/startupwos.o $O/hello.o \
   -L$NB -L$LB -L/gg/ppc-warpos/lib -lc -lglosswos -lm -lgccwos -lc \
   /gg/ppc-warpos/lib/end.o \
   > $O/hc.out 2> $O/hc.trace
echo "ld exit: $?"
ls -la $O/hello_c.exe 2>&1 | head -1
file -b $O/hello_c.exe 2>&1
grep -n "Section has" $O/hc.trace
echo "--- refusals / errors ---"
grep -o "no equivalent for ELF reloc [A-Za-z0-9_]* (type [0-9]*)" $O/hc.trace | sort | uniq -c
grep -E "out of range|undefined|target_sec==UND|final link failed|Base symbol|unsupported" $O/hc.trace | head -6
