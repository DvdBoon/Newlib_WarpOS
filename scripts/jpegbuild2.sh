#!/bin/sh
export PATH=/gg/bin:$PATH
B=/mnt/d/tmp/wos-libs/jpeg/v10/jpeg-10
OLD=/gg/ppc-warpos/newlib/lib/libjpeg.a
K=/mnt/d/tmp/wos-libs/jpeg/keep
mkdir -p $K
cd $B || exit 1

echo "##### 1. the three variables that make up LIBOBJECTS #####"
grep -nE "^CLIBOBJECTS|^DLIBOBJECTS|^COMOBJECTS|^LIBOBJECTS" makefile.ansi | sed 's/^/  /'

echo
echo "##### 2. ask make to expand it, rather than parsing it myself #####"
printf 'include makefile.ansi\n\nshowobjs:\n\t@echo $(LIBOBJECTS)\n' > $K/show.mk
LIBOBJ=$(make -f $K/show.mk showobjs 2>/dev/null)
printf "  make returned %s words\n" "$(echo $LIBOBJ | wc -w)"
echo "$LIBOBJ" | tr ' ' '\n' | grep -c '\.o$' | sed 's/^/  ending in .o: /'
echo "$LIBOBJ" | tr ' ' '\n' | grep '\.o$' | tr '\n' ' ' | fold -w 96 -s | sed 's/^/    /'
echo

echo
echo "##### 3. does every one have a source file? #####"
missing=0
for o in $LIBOBJ; do
  case "$o" in *.o) ;; *) continue ;; esac
  [ -f "${o%.o}.c" ] || { printf "    no source for %s\n" "$o"; missing=$((missing+1)); }
done
printf "  sources missing: %s\n" "$missing"

echo
echo "##### 4. rebuild from clean #####"
rm -f *.o libjpeg.a
: > $K/build2.log
n=0
for o in $LIBOBJ; do
  case "$o" in *.o) ;; *) continue ;; esac
  ppc-morphos-gcc --specs=warpup -O2 -I. -c "${o%.o}.c" -o "$o" >> $K/build2.log 2>&1
  n=$((n+1))
done
printf "  compiled %s sources, produced %s objects\n" "$n" "$(ls -1 *.o 2>/dev/null | wc -l)"
printf "  errors: %s   warnings: %s\n" \
  "$(grep -c 'error:' $K/build2.log)" "$(grep -c 'warning:' $K/build2.log)"
grep "error:" $K/build2.log | head -10 | sed 's/^/    /'
grep "warning:" $K/build2.log | head -15 | sed 's/^/    /'

echo
echo "##### 5. archive #####"
ppc-morphos-ar rcs libjpeg.a $(echo "$LIBOBJ" | tr ' ' '\n' | grep '\.o$' | tr '\n' ' ') 2>$K/ar2.log
ppc-morphos-ranlib libjpeg.a 2>>$K/ar2.log
[ -s $K/ar2.log ] && head -3 $K/ar2.log | sed 's/^/    /'
[ -f libjpeg.a ] || { echo "  NOT BUILT"; exit 1; }
printf "  new v10: %s bytes, %s members\n" "$(stat -c%s libjpeg.a)" "$(ppc-morphos-ar t libjpeg.a | wc -l)"
printf "  old 9d:  %s bytes, %s members\n" "$(stat -c%s $OLD)" "$(ppc-morphos-ar t $OLD | wc -l)"
printf "  new      HA=%s LO=%s\n" \
  "$(ppc-morphos-readelf -r libjpeg.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r libjpeg.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
printf "  installed HA=%s LO=%s\n" \
  "$(ppc-morphos-readelf -r $OLD 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $OLD 2>/dev/null | grep -c R_PPC_ADDR16_LO)"

echo
echo "##### 6. symbols #####"
ppc-morphos-nm libjpeg.a 2>/dev/null | awk '$2=="T"{print $3}' | sort -u > $K/new.sym
ppc-morphos-nm $OLD      2>/dev/null | awk '$2=="T"{print $3}' | sort -u > $K/old.sym
printf "  v10: %s   9d: %s\n" "$(wc -l < $K/new.sym)" "$(wc -l < $K/old.sym)"
echo "  --- in 9d but not v10 ---"
comm -23 $K/old.sym $K/new.sym | sed 's/^/    /'
printf "    count: %s\n" "$(comm -23 $K/old.sym $K/new.sym | wc -l)"
echo "  --- new in v10 ---"
comm -13 $K/old.sym $K/new.sym | sed 's/^/    /'
printf "    count: %s\n" "$(comm -13 $K/old.sym $K/new.sym | wc -l)"

echo
echo "##### 7. the two consumers, against a real library this time #####"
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
echo "##### 8. are testorig.jpg and testimg.jpg the same file? #####"
printf "  testorig.jpg %s bytes   testimg.jpg %s bytes\n" \
  "$(stat -c%s testorig.jpg)" "$(stat -c%s testimg.jpg)"
cmp -s testorig.jpg testimg.jpg && echo "  identical" || echo "  they differ"
sha256sum testorig.jpg testimg.jpg testimg.ppm testimgp.jpg testprog.jpg 2>/dev/null | sed 's/^/  /'
