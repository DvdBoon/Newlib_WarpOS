#!/bin/sh
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rl-build
B=/mnt/d/tmp/libgloss-ll-build
R=/mnt/d/tmp/Newlib_WarpOS-git
G=/gg/ppc-warpos/newlib/include
W=/mnt/d/tmp/serial; rm -rf $W; mkdir -p $W/old/sys $W/old2/sys $W/out
INC="-I. -I$S/libgloss -I$NB/targ-include -I$S/newlib/libc/include"

echo "########## what dirname.c includes ##########"
grep -n '#include' $R/libgloss/dirname.c | sed 's/^/  /'
printf "  installed dirname.o member: %s b\n" "$(stat -c%s /mnt/d/tmp/lgverify/mem/dirname.o)"

echo
echo "########## the pre-selfcontained backups available ##########"
ls -l $G/*.pre-selfcontained $G/sys/*.pre-selfcontained 2>/dev/null | sed 's/^/  /'
ls -l $G/newlib.h.pre-* 2>/dev/null | sed 's/^/  /'

echo
echo "########## stage A: the four pre-selfcontained headers ##########"
cp $G/ndbm.h.pre-selfcontained      $W/old/ndbm.h
cp $G/regex.h.pre-selfcontained     $W/old/regex.h
cp $G/sys/dirent.h.pre-selfcontained $W/old/sys/dirent.h
cp $G/sys/utime.h.pre-selfcontained  $W/old/sys/utime.h
ls $W/old $W/old/sys | sed 's/^/  /'

echo "########## stage B: those four PLUS newlib.h before the two defines ##########"
cp $W/old/ndbm.h $W/old/regex.h $W/old2/ 2>/dev/null
cp $W/old/sys/dirent.h $W/old/sys/utime.h $W/old2/sys/ 2>/dev/null
cp $G/newlib.h.pre-iolonglong-20261130 $W/old2/newlib.h
printf "  newlib.h staged: %s b (installed is %s b)\n" "$(stat -c%s $W/old2/newlib.h)" "$(stat -c%s $G/newlib.h)"

serial() { ppc-morphos-nm --defined-only "$1" 2>/dev/null | awk '$2=="b"{print $3}' | head -1; }

echo
echo "########## three builds, same recipe, different headers in front ##########"
( cd $B && ppc-morphos-gcc --specs=warpup -O2 -mrelocatable $INC -c $R/libgloss/dirname.c -o $W/out/now.o ) 2>&1 | sed 's/^/    /'
( cd $B && ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -I$W/old  $INC -c $R/libgloss/dirname.c -o $W/out/A.o ) 2>&1 | sed 's/^/    /'
( cd $B && ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -I$W/old2 $INC -c $R/libgloss/dirname.c -o $W/out/B.o ) 2>&1 | sed 's/^/    /'
for t in now A B; do
  cp $W/out/$t.o $W/out/s_$t.o && ppc-morphos-strip --strip-debug $W/out/s_$t.o
  printf "  %-4s %7s b  serial %-16s vs installed member: %s\n" "$t" \
    "$(stat -c%s $W/out/s_$t.o)" "$(serial $W/out/s_$t.o)" \
    "$(cmp -s $W/out/s_$t.o /mnt/d/tmp/lgverify/mem/dirname.o && echo 'BYTE-IDENTICAL' || echo differs)"
done
printf "  installed member serial: %s\n" "$(serial /mnt/d/tmp/lgverify/mem/dirname.o)"
