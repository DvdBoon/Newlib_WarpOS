#!/bin/sh
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rel-build
OLD=$S/newlib/warpos/libglosswos
B=/mnt/d/tmp/libgloss-rel-build

# Join backslash continuations, then pull out the object lists.
JOINED=/tmp/lg_joined.mk
sed -e :a -e '/\\$/N; s/\\\n//; ta' $OLD/Makefile > $JOINED

echo "##### the assignments we care about #####"
grep -oE "^(OBJS|EVALOBJS|OUTPUTS|CRT0) *=.*" $JOINED | cut -c1-200

echo
echo "##### object names, de-duplicated #####"
{ grep -oE "^OBJS *=.*" $JOINED | sed 's/^OBJS *= *//'
  grep -oE "^EVALOBJS *=.*" $JOINED | sed 's/^EVALOBJS *= *//'
} | tr ' ' '\n' | grep -E '\.o$' | grep -v '\$' | sort -u > $B/objs2.txt
printf "distinct objects listed: %s\n" "$(wc -l < $B/objs2.txt)"

# Anything in the port not named by the Makefile, for completeness.
(cd $S/libgloss/warpos && ls *.c) | sed 's/\.c$/.o/' | sort -u > /tmp/allc.txt
printf ".c files in the port   : %s\n" "$(wc -l < /tmp/allc.txt)"
echo "--- listed but no source ---"
comm -23 $B/objs2.txt /tmp/allc.txt | tr '\n' ' '
echo
echo "--- source but not listed ---"
comm -13 $B/objs2.txt /tmp/allc.txt | tr '\n' ' '
echo

cd $B || exit 1
rm -f $B/*.o $B/libglosswos.a
INC="-I. -I$S/libgloss -I$NB/targ-include -I$S/newlib/libc/include"
FAIL=0; OK=0
: > $B/fails2.txt
for o in $(cat $B/objs2.txt); do
  c=$(echo "$o" | sed 's/\.o$/.c/')
  src=$S/libgloss/warpos/$c
  [ -f "$src" ] || continue
  if ppc-morphos-gcc --specs=warpup -O2 -mrelocatable $INC -c "$src" -o "$B/$o" \
       > "$B/$o.log" 2>&1; then
    OK=$((OK+1))
  else
    FAIL=$((FAIL+1)); echo "=== $c ===" >> $B/fails2.txt
    head -4 "$B/$o.log" >> $B/fails2.txt
  fi
done
echo "compiled OK: $OK   failed: $FAIL"
echo "--- failures ---"
head -40 $B/fails2.txt

echo
echo "##### archive and check #####"
ppc-morphos-ar rc $B/libglosswos.a $B/*.o 2>&1
ppc-morphos-ranlib $B/libglosswos.a 2>&1
ls -la $B/libglosswos.a
printf "members: %s   (prebuilt 103)\n" "$(ppc-morphos-ar t $B/libglosswos.a 2>/dev/null | wc -l)"
printf "new  HA=%s LO=%s\n" \
  "$(ppc-morphos-readelf -r $B/libglosswos.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $B/libglosswos.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
echo "--- types ---"
ppc-morphos-readelf -r $B/libglosswos.a 2>/dev/null | awk '/^0/{print $3}' | sort | uniq -c | sort -rn
