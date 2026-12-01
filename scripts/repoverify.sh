#!/bin/sh
# Compile every libgloss source from the REPO copy and compare the objects
# with the ones the installed archive was built from.
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rl-build
B=/mnt/d/tmp/libgloss-ll-build
R=/mnt/d/tmp/Newlib_WarpOS-git/libgloss
K=/mnt/d/tmp/wos-libs/flac/keep/repoobj
rm -rf $K; mkdir -p $K

cd $B || exit 1
INC="-I. -I$S/libgloss -I$NB/targ-include -I$S/newlib/libc/include"

echo "##### 1. compile every .c in the repo's libgloss/ #####"
ok=0; fail=0; : > $K/fails.txt
for c in $R/*.c; do
  b=$(basename "$c" .c)
  if ppc-morphos-gcc --specs=warpup -O2 -mrelocatable $INC -c "$c" -o "$K/$b.o" \
       > "$K/$b.log" 2>&1; then ok=$((ok+1))
  else fail=$((fail+1)); { echo "=== $b ==="; head -5 "$K/$b.log"; } >> $K/fails.txt; fi
done
printf "  compiled %s   failed %s\n" "$ok" "$fail"
[ -s $K/fails.txt ] && head -30 $K/fails.txt | sed 's/^/    /'
printf "  warnings across all: %s\n" "$(cat $K/*.log 2>/dev/null | grep -c 'warning:')"
cat $K/*.log 2>/dev/null | grep 'warning:' | sed 's#.*/##' | sort | uniq -c | sort -rn | head -12 | sed 's/^/    /'

echo
echo "##### 2. do the repo objects match what the installed archive was built from? #####"
same=0; diff=0; absent=0
: > $K/objdiff.txt
for o in $K/*.o; do
  b=$(basename "$o")
  if [ -f "$B/$b" ]; then
    if cmp -s "$o" "$B/$b"; then same=$((same+1)); else diff=$((diff+1)); echo "$b" >> $K/objdiff.txt; fi
  else absent=$((absent+1)); echo "ABSENT-IN-BUILD $b" >> $K/objdiff.txt; fi
done
printf "  identical %s   different %s   not in build dir %s\n" "$same" "$diff" "$absent"
[ -s $K/objdiff.txt ] && { echo "  --- which ---"; cat $K/objdiff.txt | sed 's/^/      /'; }

echo
echo "##### 3. open.o from the repo copy vs the one now installed #####"
T=$(mktemp -d); ( cd $T && ppc-morphos-ar x /gg/ppc-warpos/newlib/lib/libglosswos.a open.o )
printf "  repo-built open.o %s b   installed (stripped) %s b\n" \
  "$(stat -c%s $K/open.o)" "$(stat -c%s $T/open.o)"
cp $K/open.o $T/open.strip.o
ppc-morphos-strip --strip-debug $T/open.strip.o 2>/dev/null
printf "  repo-built open.o, stripped: %s b   identical to installed: %s\n" \
  "$(stat -c%s $T/open.strip.o)" "$(cmp -s $T/open.strip.o $T/open.o && echo YES || echo no)"
rm -rf $T

echo
echo "##### 4. HA/LO across every repo-built object #####"
printf "  HA=%s LO=%s\n" \
  "$(ppc-morphos-readelf -r $K/*.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $K/*.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
