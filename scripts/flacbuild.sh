#!/bin/sh
export PATH=/gg/bin:$PATH
D=/mnt/d/tmp/wos-libs/flac
F=$D/flac-1.5.0
NL=/gg/ppc-warpos/newlib/lib
K=$D/keep
cd $F || exit 1

INCS="-I. -Iinclude -Isrc/libFLAC/include"

echo "##### 1. build libFLAC: all 33 sources #####"
rm -f src/libFLAC/*.o libFLAC.a libFLAC++.a
: > $K/build.log
n=0
for c in src/libFLAC/*.c; do
  ppc-morphos-gcc --specs=warpup -O2 $INCS -DHAVE_CONFIG_H \
    -c "$c" -o "${c%.c}.o" >> $K/build.log 2>&1
  n=$((n+1))
done
printf "  compiled %s, objects %s, errors %s, warnings %s\n" "$n" \
  "$(ls -1 src/libFLAC/*.o 2>/dev/null | wc -l)" \
  "$(grep -c 'error:' $K/build.log)" "$(grep -c 'warning:' $K/build.log)"
echo "  --- errors ---"
grep "error:" $K/build.log | head -12 | sed 's/^/    /'
echo "  --- warnings ---"
grep "warning:" $K/build.log | head -10 | sed 's/^/    /'

echo
echo "##### 2. did the x86 intrinsics compile to nothing, as expected? #####"
for o in src/libFLAC/lpc_intrin_sse2.o src/libFLAC/fixed_intrin_avx2.o src/libFLAC/lpc_intrin_neon.o; do
  [ -f "$o" ] && printf "  %-38s %s bytes, %s symbols\n" "$(basename $o)" \
    "$(stat -c%s $o)" "$(ppc-morphos-nm $o 2>/dev/null | awk 'NF==3 && $2!="U"' | wc -l)"
done

echo
echo "##### 3. archive libFLAC #####"
ppc-morphos-ar rcs libFLAC.a src/libFLAC/*.o 2>/dev/null
ppc-morphos-ranlib libFLAC.a 2>/dev/null
printf "  new: %s bytes (%s members)  installed 1.3.0: %s bytes (%s members)\n" \
  "$(stat -c%s libFLAC.a)" "$(ppc-morphos-ar t libFLAC.a | wc -l)" \
  "$(stat -c%s $NL/libFLAC.a)" "$(ppc-morphos-ar t $NL/libFLAC.a | wc -l)"
printf "  new HA=%s LO=%s   installed HA=%s LO=%s\n" \
  "$(ppc-morphos-readelf -r libFLAC.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r libFLAC.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)" \
  "$(ppc-morphos-readelf -r $NL/libFLAC.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $NL/libFLAC.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"

echo
echo "##### 4. build libFLAC++ #####"
: > $K/cxx.log
for c in src/libFLAC++/*.cpp; do
  ppc-morphos-g++ --specs=warpup -O2 $INCS -DHAVE_CONFIG_H \
    -c "$c" -o "${c%.cpp}.o" >> $K/cxx.log 2>&1
done
printf "  objects %s  errors %s  warnings %s\n" "$(ls -1 src/libFLAC++/*.o 2>/dev/null | wc -l)" \
  "$(grep -c 'error:' $K/cxx.log)" "$(grep -c 'warning:' $K/cxx.log)"
grep "error:" $K/cxx.log | head -10 | sed 's/^/    /'
ppc-morphos-ar rcs libFLAC++.a src/libFLAC++/*.o 2>/dev/null
ppc-morphos-ranlib libFLAC++.a 2>/dev/null
printf "  new: %s bytes (%s members)  installed: %s bytes (%s members)\n" \
  "$(stat -c%s libFLAC++.a 2>/dev/null)" "$(ppc-morphos-ar t libFLAC++.a 2>/dev/null | wc -l)" \
  "$(stat -c%s $NL/libFLAC++.a)" "$(ppc-morphos-ar t $NL/libFLAC++.a | wc -l)"
printf "  HA=%s LO=%s   (installed %s/%s)\n" \
  "$(ppc-morphos-readelf -r libFLAC++.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r libFLAC++.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)" \
  "$(ppc-morphos-readelf -r $NL/libFLAC++.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $NL/libFLAC++.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"

echo
echo "##### 5. the ten symbols libSDL_mixer actually needs from libFLAC #####"
ppc-morphos-nm libFLAC.a 2>/dev/null | awk 'NF==3 && $2!="U"{print $3}' | sort -u > $K/new.names
miss=0
for s in $(ppc-morphos-nm $NL/libSDL_mixer.a 2>/dev/null | awk '$1=="U" && $2 ~ /^FLAC__/{print $2}' | sort -u); do
  grep -qx "$s" $K/new.names || { printf "    MISSING %s\n" "$s"; miss=$((miss+1)); }
done
printf "  absent from the new build: %s\n" "$miss"

echo
echo "##### 6. ogg dependency, and the public API #####"
printf "  ogg symbols needed: %s\n" \
  "$(ppc-morphos-nm libFLAC.a 2>/dev/null | awk '$1=="U" && $2 ~ /^ogg/{print $2}' | sort -u | wc -l)"
miss=0; n=0
ppc-morphos-nm $NL/libogg.a 2>/dev/null | awk 'NF==3 && $2!="U"{print $3}' | sort -u > $K/ogg.names
for s in $(ppc-morphos-nm libFLAC.a 2>/dev/null | awk '$1=="U" && $2 ~ /^ogg/{print $2}' | sort -u); do
  n=$((n+1)); grep -qx "$s" $K/ogg.names || { printf "    unresolved: %s\n" "$s"; miss=$((miss+1)); }
done
printf "  unresolved against the installed libogg: %s of %s\n" "$miss" "$n"
printf "  FLAC__ symbols exported: new %s, installed %s\n" \
  "$(ppc-morphos-nm libFLAC.a 2>/dev/null | awk 'NF==3 && $2!="U" && $3 ~ /^FLAC__/' | wc -l)" \
  "$(ppc-morphos-nm $NL/libFLAC.a 2>/dev/null | awk 'NF==3 && $2!="U" && $3 ~ /^FLAC__/' | wc -l)"
