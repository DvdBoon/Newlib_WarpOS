#!/bin/sh
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rl-build
B=/mnt/d/tmp/libgloss-ll-build
R=/mnt/d/tmp/Newlib_WarpOS-git/libgloss
K=/mnt/d/tmp/glosswarn
rm -rf $K; mkdir -p $K

cd $B || exit 1
INC="-I. -I$S/libgloss -I$NB/targ-include -I$S/newlib/libc/include"

echo "##### 1. compile every source with -Wall -Wextra #####"
ok=0; fail=0
for c in $R/*.c; do
  b=$(basename "$c" .c)
  if ppc-morphos-gcc --specs=warpup -O2 -Wall -Wextra $INC -c "$c" -o "$K/$b.o" \
       > "$K/$b.log" 2>&1; then ok=$((ok+1)); else fail=$((fail+1)); fi
done
cat $K/*.log > $K/all.log 2>/dev/null
printf "  compiled %s   failed %s\n" "$ok" "$fail"
printf "  warning lines: %s   error lines: %s\n" \
  "$(grep -c 'warning:' $K/all.log)" "$(grep -c 'error:' $K/all.log)"

echo
echo "##### 2. by warning class #####"
grep -o '\[-W[a-z0-9=-]*\]' $K/all.log | sort | uniq -c | sort -rn | sed 's/^/  /'
printf "  unclassified (no [-W...] tag): %s\n" \
  "$(grep 'warning:' $K/all.log | grep -vc '\[-W')"

echo
echo "##### 3. by file, worst first #####"
grep 'warning:' $K/all.log | sed 's#^.*/##; s/:.*//' | sort | uniq -c | sort -rn | head -25 | sed 's/^/  /'

echo
echo "##### 4. the classes that can hide a real defect, in full #####"
for w in -Wuninitialized -Wmaybe-uninitialized -Wreturn-type -Wimplicit-function-declaration \
         -Wimplicit-int -Wint-conversion -Wincompatible-pointer-types -Wparentheses \
         -Wsequence-point -Wformat -Wsign-compare -Wstrict-aliasing -Warray-bounds \
         -Wmemset-transposed-args -Wnonnull -Wunused-but-set-variable -Wdangling-else \
         -Wlogical-op -Wshift-count-overflow -Wmisleading-indentation; do
  n=$(grep -c -- "\[$w\]" $K/all.log)
  [ "$n" = "0" ] && continue
  printf "\n  === %s (%s) ===\n" "$w" "$n"
  grep -- "\[$w\]" $K/all.log | sed 's#.*/libgloss/#    #' | head -20
done

echo
echo "##### 5. anything unclassified #####"
grep 'warning:' $K/all.log | grep -v '\[-W' | sed 's#.*/libgloss/#  #' | head -15
