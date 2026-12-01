#!/bin/sh
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rel-build
OLD=$S/newlib/warpos/libglosswos
B=/mnt/d/tmp/libgloss-rel-build

rm -rf $B; mkdir -p $B || exit 1
cd $B || exit 1
cp $OLD/config.h $B/ || exit 1

# The OBJS list from the old generated Makefile, joining its continuations.
awk '/^OBJS *=/{inobj=1} inobj{gsub(/\\$/,""); printf "%s ", $0; if ($0 !~ /\\$/ && NR>1 && !/^OBJS *=/) exit} ' \
    $OLD/Makefile | sed 's/^OBJS *= *//' > $B/objs.txt
# Fallback: if that produced nothing useful, take every .c in the port.
if [ "$(wc -w < $B/objs.txt)" -lt 10 ]; then
  echo "(OBJS extraction thin; using every .c instead)"
  (cd $S/libgloss/warpos && ls *.c) | sed 's/\.c$/.o/' | tr '\n' ' ' > $B/objs.txt
fi
printf "objects to build: %s\n" "$(wc -w < $B/objs.txt)"

INC="-I. -I$S/libgloss -I$NB/targ-include -I$S/newlib/libc/include"
FAIL=0; OK=0
: > $B/fails.txt
for o in $(cat $B/objs.txt); do
  c=$(echo "$o" | sed 's/\.o$/.c/')
  src=$S/libgloss/warpos/$c
  if [ ! -f "$src" ]; then echo "MISSING SOURCE $c" >> $B/fails.txt; continue; fi
  if ppc-morphos-gcc --specs=warpup -O2 -mrelocatable $INC -c "$src" -o "$B/$o" \
       > "$B/$o.log" 2>&1; then
    OK=$((OK+1))
  else
    FAIL=$((FAIL+1))
    echo "=== $c ===" >> $B/fails.txt
    head -4 "$B/$o.log" >> $B/fails.txt
  fi
done
echo "compiled OK: $OK   failed: $FAIL"

echo
echo "##### failures #####"
head -40 $B/fails.txt

echo
echo "##### archive #####"
ppc-morphos-ar rc $B/libglosswos.a $B/*.o 2>&1
ppc-morphos-ranlib $B/libglosswos.a 2>&1
ls -la $B/libglosswos.a 2>&1
printf "members: %s   (prebuilt has 103)\n" "$(ppc-morphos-ar t $B/libglosswos.a 2>/dev/null | wc -l)"

echo
echo "##### THE CHECK #####"
printf "new libglosswos.a  HA=%s LO=%s\n" \
  "$(ppc-morphos-readelf -r $B/libglosswos.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $B/libglosswos.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
printf "prebuilt           HA=%s LO=%s\n" \
  "$(ppc-morphos-readelf -r /gg/ppc-warpos/newlib/lib/libglosswos.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r /gg/ppc-warpos/newlib/lib/libglosswos.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
echo "--- types in the new one ---"
ppc-morphos-readelf -r $B/libglosswos.a 2>/dev/null | awk '/^0/{print $3}' | sort | uniq -c | sort -rn
