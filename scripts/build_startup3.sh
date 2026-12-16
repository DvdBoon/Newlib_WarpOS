#!/bin/sh
export PATH=/gg/bin:$PATH
G=/mnt/d/tmp/Newlib_WarpOS-git
NB=/mnt/d/tmp/newlib-rel-build
LB=/mnt/d/tmp/libgloss-rel-build
V=/mnt/d/tmp/wosstart
O=/mnt/d/tmp/hellotest
LD=/home/dennis/bu-ppc-install/bin/ppc-amigaos-ld

echo "##### compile #####"
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable \
  -c $G/startup/startupwos.c -o $O/startupwos.o 2>$O/su3.err
echo "exit: $?"
grep -vE "^$" $O/su3.err | head -6

if [ -f $O/startupwos.o ]; then
  printf "HA=%s LO=%s  %s bytes\n" \
    "$(ppc-morphos-readelf -r $O/startupwos.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
    "$(ppc-morphos-readelf -r $O/startupwos.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)" \
    "$(stat -c%s $O/startupwos.o)"
  echo "--- the _start entry as generated ---"
  ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -S -o /tmp/su3.s $G/startup/startupwos.c 2>/dev/null
  sed -n '/_start:/,/^\s*\.string/p' /tmp/su3.s | head -8
  echo "--- where savedlr/savedsp land in __start (r8/r9 = args 6,7) ---"
  awk '/^__start:/{f=1} f&&c<22{print "    " $0; c++}' /tmp/su3.s | grep -nE "r?8|r?9|stw|mflr|bcl" | head -8
fi

echo
echo "##### is sbrk anywhere? #####"
for a in $LB/libglosswos.a $NB/libc.a /gg/ppc-warpos/newlib/lib/libglosswos.a; do
  printf "  %-50s %s\n" "$(basename $a) ($(dirname $a))" \
    "$(ppc-morphos-nm $a 2>/dev/null | grep -cE ' T sbrk$')"
done
echo "--- which source defines sbrk? ---"
grep -rln "sbrk" /mnt/d/tmp/newlib-warpos-src/newlib-3.2.0/libgloss/warpos 2>/dev/null | head -5
echo "--- is sbrk.c in the OBJS list I used? ---"
grep -c "sbrk" /mnt/d/tmp/libgloss-rel-build/objs2.txt 2>/dev/null

echo
echo "########## THE LINK ##########"
rm -f $O/hello_d.exe
$LD -o $O/hello_d.exe \
   $V/wosstart68k.o $O/startupwos.o $O/hello.o \
   -L$NB -L$LB -L/gg/ppc-warpos/lib -lc -lglosswos -lm -lgccwos -lc -lglosswos \
   /gg/ppc-warpos/lib/end.o \
   > $O/hd.out 2> $O/hd.trace
echo "ld exit: $?"
ls -la $O/hello_d.exe 2>&1 | head -1
file -b $O/hello_d.exe 2>&1
grep -n "Section has" $O/hd.trace
echo "--- errors ---"
grep -o "no equivalent for ELF reloc [A-Za-z0-9_]* (type [0-9]*)" $O/hd.trace | sort | uniq -c
grep -E "undefined reference|out of range|final link failed|unsupported" $O/hd.trace | head -6
