#!/bin/sh
export PATH=/gg/bin:$PATH
B=/mnt/d/tmp/newlib-rel-build
cd $B || exit 1

make -k -j"$(nproc)" > $B/make2.log 2>&1
echo "make exit: $?" >> $B/make2.log

echo "=== REBUILD FINISHED ==="
tail -1 $B/make2.log

echo
echo "=== failures ==="
printf "Error lines      : %s\n" "$(grep -c 'Error [0-9]' $B/make2.log)"
printf "relocatable errs : %s\n" "$(grep -c 'relocation cannot be done when using -mrelocatable' $B/make2.log)"
grep -n "Error [0-9]" $B/make2.log | head

echo
echo "=== archives ==="
ls -la $B/libc.a $B/libm.a 2>&1

echo
echo "=== THE CHECKS ==="
printf "libc.a HA : %s\n" "$(ppc-morphos-readelf -r $B/libc.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)"
printf "libc.a LO : %s\n" "$(ppc-morphos-readelf -r $B/libc.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
printf "libm.a HA : %s\n" "$(ppc-morphos-readelf -r $B/libm.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)"
printf "members   : %s\n" "$(ppc-morphos-ar t $B/libc.a 2>/dev/null | wc -l)"
echo "--- is printf in there now? ---"
ppc-morphos-nm $B/libc.a 2>/dev/null | grep -E " T (printf|_printf_r)$" || echo "(printf still missing)"
echo "--- relocation types in libc.a ---"
ppc-morphos-readelf -r $B/libc.a 2>/dev/null | awk '/^0/{print $3}' | sort | uniq -c | sort -rn
