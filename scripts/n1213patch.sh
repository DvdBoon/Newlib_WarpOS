#!/bin/sh
export PATH=/gg/bin:$PATH
NL=/gg/ppc-warpos/newlib/lib
G=/mnt/d/tmp/gcctest
K=/mnt/d/tmp/n1213
P=$K/patchlib
rm -rf $P; mkdir -p $P

echo "##### 1. patch a LOCAL copy with printf.o only (openr.o is already identical) #####"
cp $NL/libcwos.a $P/libcwos.a
( cd $K && ppc-morphos-ar r $P/libcwos.a lib_a-printf.o ) 2>&1 | sed 's/^/    /'
ppc-morphos-ranlib $P/libcwos.a
ppc-morphos-strip --strip-debug $P/libcwos.a 2>/dev/null
ppc-morphos-ranlib $P/libcwos.a
printf "  installed %s b -> patched %s b, members %s\n" \
  "$(stat -c%s $NL/libcwos.a)" "$(stat -c%s $P/libcwos.a)" "$(ppc-morphos-ar t $P/libcwos.a | wc -l)"

echo
echo "##### 2. which members differ (expect 1: printf) #####"
rm -rf $K/a_i $K/a_n; mkdir -p $K/a_i $K/a_n
( cd $K/a_i && ppc-morphos-ar x $NL/libcwos.a )
( cd $K/a_n && ppc-morphos-ar x $P/libcwos.a )
d=0; : > $K/which.txt
for f in $K/a_i/*.o; do
  m=$(basename $f); cmp -s "$f" "$K/a_n/$m" || { d=$((d+1)); echo "$m" >> $K/which.txt; }
done
printf "  differing: %s of %s\n" "$d" "$(ls -1 $K/a_i/*.o | wc -l)"
sort $K/which.txt | sed 's/^/      /'

echo
echo "##### 3. compile the 11-block probe (not linked) #####"
ppc-morphos-gcc --specs=warpup -O2 -Wall -c $G/envtest.c -o $K/envtest.o 2> $K/et.log
printf "  compile exit %s  %s b  errors %s  warnings %s\n" "$?" \
  "$([ -f $K/envtest.o ] && stat -c%s $K/envtest.o || echo NONE)" \
  "$(grep -c 'error:' $K/et.log)" "$(grep -c 'warning:' $K/et.log)"
grep -E 'error:|warning:' $K/et.log | head -8 | sed 's/^/    /'
echo "  does it reference _printf_r?"
ppc-morphos-nm --undefined-only $K/envtest.o | grep -E "printf" | sed 's/^/      /'
printf "  /gg still %s b\n" "$(stat -c%s $NL/libcwos.a)"
