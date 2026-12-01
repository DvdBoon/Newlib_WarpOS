#!/bin/sh
export PATH=/gg/bin:$PATH
B=/mnt/d/tmp/wos-libs/jpeg/v10/jpeg-10
OLD=/gg/ppc-warpos/newlib/lib/libjpeg.a
OLDINC=/gg/ppc-warpos/include
K=/mnt/d/tmp/wos-libs/jpeg/keep
mkdir -p $K
cd $B || exit 1

echo "##### 1. remove my earlier jconfig.h copy; start from upstream's template #####"
rm -f jconfig.h
printf "  upstream templates present: %s\n" "$(ls -1 jconfig.* 2>/dev/null | tr '\n' ' ')"

echo
echo "##### 2. how does the installed jconfig.h differ from v10's template? #####"
grep -vE '^\s*($|/\*|\*)' jconfig.txt | grep -E '#define|#undef' | sort > $K/tmpl.txt
grep -vE '^\s*($|/\*|\*)' $OLDINC/jconfig.h | grep -E '#define|#undef' | sort > $K/inst.txt
printf "  template lines: %s   installed lines: %s\n" "$(wc -l < $K/tmpl.txt)" "$(wc -l < $K/inst.txt)"
echo "  --- in the installed one, not in the template ---"
comm -13 $K/tmpl.txt $K/inst.txt | sed 's/^/    /'
echo "  --- in the template, not in the installed one ---"
comm -23 $K/tmpl.txt $K/inst.txt | sed 's/^/    /'

echo
echo "##### 3. use the installed jconfig.h: it is tailored to this target #####"
cp $OLDINC/jconfig.h jconfig.h
printf "  jconfig.h in place: %s bytes\n" "$(stat -c%s jconfig.h)"

echo
echo "##### 4. the library object list from upstream's makefile #####"
grep -nE "^LIBSOURCES|^LIBOBJECTS|^SYSDEPSOURCES" makefile.ansi 2>/dev/null | head -6 | sed 's/^/  /'
LIBOBJ=$(sed -n '/^LIBOBJECTS/,/^$/p' makefile.ansi 2>/dev/null | tr '\\' ' ' | tr -s ' \n' ' ' | sed 's/^LIBOBJECTS *= *//')
printf "  objects: %s\n" "$(echo $LIBOBJ | wc -w)"
echo "$LIBOBJ" | tr ' ' '\n' | grep -c '\.o$' | sed 's/^/  ending in .o: /'

echo
echo "##### 5. build them #####"
rm -f *.o libjpeg.a
: > $K/build.log
n=0
for o in $LIBOBJ; do
  case "$o" in *.o) ;; *) continue ;; esac
  c="${o%.o}.c"
  [ -f "$c" ] || { printf "  missing source: %s\n" "$c"; continue; }
  ppc-morphos-gcc --specs=warpup -O2 -I. -c "$c" -o "$o" >> $K/build.log 2>&1
  n=$((n+1))
done
printf "  compiled %s sources\n" "$n"
printf "  objects produced: %s\n" "$(ls -1 *.o 2>/dev/null | wc -l)"
printf "  errors: %s   warnings: %s\n" \
  "$(grep -c 'error:' $K/build.log)" "$(grep -c 'warning:' $K/build.log)"
echo "  --- every error ---"
grep "error:" $K/build.log | head -12 | sed 's/^/    /'
echo "  --- every warning ---"
grep "warning:" $K/build.log | head -15 | sed 's/^/    /'

echo
echo "##### 6. archive #####"
ppc-morphos-ar rcs libjpeg.a *.o 2>$K/ar.log
ppc-morphos-ranlib libjpeg.a 2>>$K/ar.log
[ -s $K/ar.log ] && head -3 $K/ar.log | sed 's/^/    /'
[ -f libjpeg.a ] || { echo "  NOT BUILT"; exit 1; }
printf "  new: %s bytes (%s members)   installed 9d: %s bytes (%s members)\n" \
  "$(stat -c%s libjpeg.a)" "$(ppc-morphos-ar t libjpeg.a | wc -l)" \
  "$(stat -c%s $OLD)" "$(ppc-morphos-ar t $OLD | wc -l)"
printf "  new      HA=%s LO=%s\n" \
  "$(ppc-morphos-readelf -r libjpeg.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r libjpeg.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
printf "  installed HA=%s LO=%s\n" \
  "$(ppc-morphos-readelf -r $OLD 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $OLD 2>/dev/null | grep -c R_PPC_ADDR16_LO)"

echo
echo "##### 7. symbols: v10 against the installed 9d #####"
ppc-morphos-nm libjpeg.a 2>/dev/null | awk '$2=="T"{print $3}' | sort -u > $K/new.sym
ppc-morphos-nm $OLD      2>/dev/null | awk '$2=="T"{print $3}' | sort -u > $K/old.sym
printf "  v10: %s   9d: %s\n" "$(wc -l < $K/new.sym)" "$(wc -l < $K/old.sym)"
echo "  --- in 9d but not v10 ---"
comm -23 $K/old.sym $K/new.sym | head -20 | sed 's/^/    /'
printf "    count: %s\n" "$(comm -23 $K/old.sym $K/new.sym | wc -l)"
echo "  --- new in v10 ---"
comm -13 $K/old.sym $K/new.sym | head -20 | sed 's/^/    /'
printf "    count: %s\n" "$(comm -13 $K/old.sym $K/new.sym | wc -l)"

echo
echo "##### 8. do the two consumers' symbols still exist? #####"
for lib in libSDL_image libtiff; do
  a=/gg/ppc-warpos/newlib/lib/$lib.a
  [ -f "$a" ] || continue
  miss=0; n=0
  for s in $(ppc-morphos-nm "$a" 2>/dev/null | awk '$1=="U" && $2 ~ /^jpeg_/{print $2}' | sort -u); do
    n=$((n+1)); grep -qx "$s" $K/new.sym || { printf "    %s MISSING %s\n" "$lib" "$s"; miss=$((miss+1)); }
  done
  printf "  %-16s needs %s jpeg symbols, absent from v10: %s\n" "$lib" "$n" "$miss"
done

echo
echo "##### 9. upstream's test vectors #####"
ls -l $B/test*.* 2>/dev/null | awk '{printf "  %-18s %s bytes\n", $NF, $5}' | sed 's#.*/##'
echo "  --- what the makefile's test target does ---"
sed -n '/^test:/,/^$/p' makefile.ansi 2>/dev/null | sed 's/^/  /'
