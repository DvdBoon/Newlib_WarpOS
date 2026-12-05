#!/bin/sh
export PATH=/gg/bin:$PATH
G=/mnt/d/tmp/gcctest
B=/mnt/d/tmp/libgcc-rel-build
V=/mnt/d/tmp/wosstart
O=/mnt/d/tmp/hellotest
NB=/mnt/d/tmp/newlib-rel-build
LB=/mnt/d/tmp/libgloss-rel-build
LD=/home/dennis/bu-ppc-install/bin/ppc-warpos-ld

echo "##### 1. what it prints on this host (32-bit halves, so comparable) #####"
gcc -O2 -m32 -o /tmp/helpers_host $G/helpers.c 2>/dev/null \
  || gcc -O2 -o /tmp/helpers_host $G/helpers.c 2>/dev/null
/tmp/helpers_host | sed 's/^/  /'

echo
echo "##### 2. compile for WarpOS #####"
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -c $G/helpers.c -o $G/helpers.o 2>&1 | head -3
echo "  compile exit: $?"
echo "  libgcc helpers it calls:"
ppc-morphos-nm $G/helpers.o | grep ' U ' | awk '{print $2}' | tr '\n' ' '
echo

echo
echo "##### 3. hunk link #####"
rm -f $G/helpers.exe
$LD -o $G/helpers.exe \
   $V/wosstart68k.o $O/startupwos.o $G/helpers.o \
   -L$B -L$NB -L$LB \
   -lgcc -lm -lglosswos -lc -lglosswos -lgcc \
   /gg/ppc-warpos/lib/end.o > $G/hp.out 2> $G/hp.trace
echo "  ld exit: $?   size: $(stat -c%s $G/helpers.exe 2>/dev/null)"
printf "  hard errors: %s\n" "$(grep -cE 'no equivalent|out of range|final link failed|undefined reference' $G/hp.trace)"

echo
echo "##### 4. which libgcc members got pulled in #####"
grep -oE "libgcc\.a\([^)]*\)" $G/hp.trace | sort -u | head -20 | sed 's/^/  /'

cp $G/helpers.exe /mnt/d/Downloads/helpers_warpos.exe 2>/dev/null
ls -l /mnt/d/Downloads/helpers_warpos.exe 2>/dev/null | sed 's/^/  /'
