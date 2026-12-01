#!/bin/sh
export PATH=/gg/bin:$PATH
NL=/gg/ppc-warpos/newlib/lib
B=/mnt/d/tmp/libgloss-ll-build
K=/mnt/d/tmp/wos-libs/flac/keep
mkdir -p $K

echo "##### is the installed archive the ll-build archive, stripped? #####"
cp $B/libglosswos.a $K/ll.S.a
ppc-morphos-strip --strip-debug $K/ll.S.a 2> $K/strip.err
ppc-morphos-ranlib $K/ll.S.a 2>> $K/strip.err
printf "  ll-build archive        %7s b\n" "$(stat -c%s $B/libglosswos.a)"
printf "  same, --strip-debug     %7s b\n" "$(stat -c%s $K/ll.S.a)"
printf "  installed               %7s b\n" "$(stat -c%s $NL/libglosswos.a)"
[ -s $K/strip.err ] && { echo "  strip stderr:"; sed 's/^/    /' $K/strip.err; }

rm -rf $K/a_inst $K/a_strip; mkdir -p $K/a_inst $K/a_strip
( cd $K/a_inst  && ppc-morphos-ar x $NL/libglosswos.a )
( cd $K/a_strip && ppc-morphos-ar x $K/ll.S.a )
same=0; diff=0; miss=0
: > $K/diffs.txt
for f in $K/a_inst/*.o; do
  m=$(basename $f)
  if [ -f "$K/a_strip/$m" ]; then
    if cmp -s "$f" "$K/a_strip/$m"; then same=$((same+1)); else diff=$((diff+1)); echo "$m" >> $K/diffs.txt; fi
  else
    miss=$((miss+1)); echo "MISSING $m" >> $K/diffs.txt
  fi
done
printf "  member-by-member: identical %s   different %s   missing %s\n" "$same" "$diff" "$miss"
[ -s $K/diffs.txt ] && { echo "  --- the ones that differ ---"; head -12 $K/diffs.txt | sed 's/^/      /'; }
printf "  installed open.o %s b   stripped-ll open.o %s b   identical: %s\n" \
  "$(stat -c%s $K/a_inst/open.o 2>/dev/null)" "$(stat -c%s $K/a_strip/open.o 2>/dev/null)" \
  "$(cmp -s $K/a_inst/open.o $K/a_strip/open.o && echo YES || echo no)"
