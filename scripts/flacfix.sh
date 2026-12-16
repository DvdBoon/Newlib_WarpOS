#!/bin/sh
export PATH=/gg/bin:$PATH
D=/mnt/d/tmp/wos-libs/flac
F=$D/flac-1.5.0
V=/mnt/d/tmp/wosstart
L=/gg/ppc-warpos/lib
NL=/gg/ppc-warpos/newlib/lib
K=$D/keep
LD=/home/dennis/bu-ppc-install/bin/ppc-amigaos-ld
cd $F || exit 1
INCS="-I. -Iinclude -Isrc/libFLAC/include -Isrc/test_libFLAC/include -Isrc/test_libs_common/include -Isrc/share"

echo "##### 1. EVERY file that references CPU_IS_, this time searching all of them #####"
grep -rln "CPU_IS_" $F/src $F/include 2>/dev/null | sed "s#$F/#  #"

echo
echo "##### 2. confirm the macro is now set before anything is rebuilt #####"
grep -nE "CPU_IS_BIG_ENDIAN|CPU_IS_LITTLE_ENDIAN|WORDS_BIGENDIAN" config.h | sed 's/^/  /'
printf '#include "config.h"\n#include "share/endswap.h"\n/* H2LE_16 must actually swap here */\nchar s[H2LE_16(0x1234) == 0x3412 ? 1 : -1];\n' > /tmp/h2.c
ppc-morphos-gcc --specs=warpup -I. -Iinclude -Isrc/share -c /tmp/h2.c -o /tmp/h2.o 2>/tmp/h2.log
if [ -f /tmp/h2.o ]; then
  echo "  H2LE_16(0x1234) == 0x3412: CONFIRMED, the swap is active"
else
  echo "  H2LE_16 IS STILL A NO-OP:"; grep -m2 error /tmp/h2.log | sed 's/^/    /'; exit 1
fi

echo
echo "##### 3. rebuild libFLAC and libFLAC++ from clean #####"
rm -f src/libFLAC/*.o src/libFLAC++/*.o libFLAC.a libFLAC++.a
: > $K/rb.log
for c in src/libFLAC/*.c; do
  ppc-morphos-gcc --specs=warpup -O2 -I. -Iinclude -Isrc/libFLAC/include -DHAVE_CONFIG_H \
    -c "$c" -o "${c%.c}.o" >> $K/rb.log 2>&1
done
for c in src/libFLAC++/*.cpp; do
  ppc-morphos-g++ --specs=warpup -O2 -I. -Iinclude -Isrc/libFLAC/include -DHAVE_CONFIG_H \
    -c "$c" -o "${c%.cpp}.o" >> $K/rb.log 2>&1
done
printf "  objects %s + %s  errors %s  warnings %s\n" \
  "$(ls -1 src/libFLAC/*.o | wc -l)" "$(ls -1 src/libFLAC++/*.o | wc -l)" \
  "$(grep -c 'error:' $K/rb.log)" "$(grep -c 'warning:' $K/rb.log)"
grep -E "error:|warning:" $K/rb.log | head -8 | sed 's/^/    /'
ppc-morphos-ar rcs libFLAC.a src/libFLAC/*.o 2>/dev/null; ppc-morphos-ranlib libFLAC.a
ppc-morphos-ar rcs libFLAC++.a src/libFLAC++/*.o 2>/dev/null; ppc-morphos-ranlib libFLAC++.a
printf "  libFLAC.a %s bytes %s members HA=%s LO=%s\n" \
  "$(stat -c%s libFLAC.a)" "$(ppc-morphos-ar t libFLAC.a | wc -l)" \
  "$(ppc-morphos-readelf -r libFLAC.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r libFLAC.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
printf "  libFLAC++.a %s bytes %s members\n" \
  "$(stat -c%s libFLAC++.a)" "$(ppc-morphos-ar t libFLAC++.a | wc -l)"

echo
echo "##### 4. did md5.o change? that is the proof the fix landed #####"
printf "  md5.o now %s bytes\n" "$(stat -c%s src/libFLAC/md5.o)"
printf "  rlwinm/rlwimi (the byte-swap instructions) in md5.o: %s\n" \
  "$(ppc-morphos-objdump -d src/libFLAC/md5.o 2>/dev/null | grep -cE 'rlwinm|rlwimi|rotlwi')"

echo
echo "##### 5. rebuild the test and relink #####"
rm -f src/test_libFLAC/*.o src/test_libs_common/*.o src/share/grabbag/*.o src/share/replaygain_analysis/*.o
: > $K/rt.log
for d in src/share/grabbag src/share/replaygain_analysis src/test_libs_common src/test_libFLAC; do
  for c in $d/*.c; do
    [ -f "$c" ] || continue
    ppc-morphos-gcc --specs=warpup -O2 $INCS -DHAVE_CONFIG_H -c "$c" -o "${c%.c}.o" >> $K/rt.log 2>&1
  done
done
printf "  objects %s  errors %s\n" \
  "$(ls -1 src/test_libFLAC/*.o src/test_libs_common/*.o src/share/grabbag/*.o src/share/replaygain_analysis/*.o 2>/dev/null | wc -l)" \
  "$(grep -c 'error:' $K/rt.log)"
grep "error:" $K/rt.log | head -6 | sed 's/^/    /'
rm -f $K/test_libFLAC.exe
$LD -s -o $K/test_libFLAC.exe $V/wosstart68k.o $L/startupwos.o \
   src/test_libFLAC/*.o src/test_libs_common/*.o src/share/grabbag/*.o \
   src/share/replaygain_analysis/*.o libFLAC.a -L$NL -L$L -logg -lm \
   -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o > /dev/null 2> $K/t.trace
printf "  ld exit %s  size %s  undefined %s\n" "$?" \
  "$(stat -c%s $K/test_libFLAC.exe 2>/dev/null)" "$(grep -c 'undefined reference' $K/t.trace)"
if [ -s $K/test_libFLAC.exe ]; then
  cp $K/test_libFLAC.exe /mnt/d/Downloads/flactest_warpos.exe
  printf "  delivered %s bytes, copy matches: %s\n" \
    "$(stat -c%s /mnt/d/Downloads/flactest_warpos.exe)" \
    "$(cmp -s $K/test_libFLAC.exe /mnt/d/Downloads/flactest_warpos.exe && echo yes || echo NO)"
fi
