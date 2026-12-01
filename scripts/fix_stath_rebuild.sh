#!/bin/sh
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rel-build
LB=/mnt/d/tmp/libgloss-rel-build
I=$S/newlib/libc/include
X=$S/newlib/libc/xinclude

echo "##### align sys/stat.h with the installed header #####"
[ -f $I/sys/stat.h.orig ] || cp -p $I/sys/stat.h $I/sys/stat.h.orig
cp -p $X/sys/stat.h $I/sys/stat.h
printf "include/sys/stat.h now matches installed: "
cmp -s $I/sys/stat.h /gg/ppc-warpos/newlib/include/sys/stat.h && echo yes || echo NO

echo
echo "##### rebuild newlib (only affected objects recompile) #####"
cd $NB || exit 1
make -k -j"$(nproc)" > $NB/make3.log 2>&1
echo "make exit: $?"
printf "errors: %s   relocatable errs: %s\n" \
  "$(grep -c 'Error [0-9]' $NB/make3.log)" \
  "$(grep -c 'relocation cannot be done' $NB/make3.log)"
printf "libc.a: %s members  HA=%s LO=%s\n" \
  "$(ppc-morphos-ar t $NB/libc.a 2>/dev/null | wc -l)" \
  "$(ppc-morphos-readelf -r $NB/libc.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $NB/libc.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"

echo
echo "##### rebuild libgloss, same include order as before #####"
cd $LB || exit 1
rm -f $LB/*.o $LB/libglosswos.a
INC="-I. -I$S/libgloss -I$NB/targ-include -I$I"
OK=0; FAIL=0; : > $LB/fails3.txt
for o in $(cat $LB/objs2.txt); do
  c=$(echo "$o" | sed 's/\.o$/.c/')
  src=$S/libgloss/warpos/$c
  [ -f "$src" ] || continue
  if ppc-morphos-gcc --specs=warpup -O2 -mrelocatable $INC -c "$src" -o "$LB/$o" \
       > "$LB/$o.log" 2>&1; then OK=$((OK+1))
  else FAIL=$((FAIL+1)); echo "=== $c ===" >> $LB/fails3.txt
       head -4 "$LB/$o.log" >> $LB/fails3.txt; fi
done
echo "compiled OK: $OK   failed: $FAIL"
head -20 $LB/fails3.txt

ppc-morphos-ar rc $LB/libglosswos.a $LB/*.o 2>&1
ppc-morphos-ranlib $LB/libglosswos.a 2>&1
printf "libglosswos.a: %s members  HA=%s LO=%s  (%s bytes)\n" \
  "$(ppc-morphos-ar t $LB/libglosswos.a 2>/dev/null | wc -l)" \
  "$(ppc-morphos-readelf -r $LB/libglosswos.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $LB/libglosswos.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)" \
  "$(stat -c%s $LB/libglosswos.a 2>/dev/null)"
