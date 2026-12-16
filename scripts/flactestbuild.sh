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

echo "##### 1. build the support libraries the test needs #####"
: > $K/t.log
for d in src/share/grabbag src/share/replaygain_analysis src/test_libs_common; do
  for c in $d/*.c; do
    [ -f "$c" ] || continue
    ppc-morphos-gcc --specs=warpup -O2 $INCS -DHAVE_CONFIG_H -c "$c" -o "${c%.c}.o" >> $K/t.log 2>&1
  done
  printf "  %-34s objects %s\n" "$d" "$(ls -1 $d/*.o 2>/dev/null | wc -l)"
done
printf "  errors %s  warnings %s\n" "$(grep -c 'error:' $K/t.log)" "$(grep -c 'warning:' $K/t.log)"
grep "error:" $K/t.log | head -10 | sed 's/^/    /'

echo
echo "##### 2. build the test itself #####"
: > $K/t2.log
for c in src/test_libFLAC/*.c; do
  ppc-morphos-gcc --specs=warpup -O2 $INCS -DHAVE_CONFIG_H -c "$c" -o "${c%.c}.o" >> $K/t2.log 2>&1
done
printf "  objects %s of 12  errors %s  warnings %s\n" \
  "$(ls -1 src/test_libFLAC/*.o 2>/dev/null | wc -l)" \
  "$(grep -c 'error:' $K/t2.log)" "$(grep -c 'warning:' $K/t2.log)"
grep "error:" $K/t2.log | head -12 | sed 's/^/    /'
grep "warning:" $K/t2.log | head -6 | sed 's/^/    /'

echo
echo "##### 3. link #####"
rm -f $K/test_libFLAC.exe
$LD -s -o $K/test_libFLAC.exe $V/wosstart68k.o $L/startupwos.o \
   src/test_libFLAC/*.o src/test_libs_common/*.o src/share/grabbag/*.o \
   src/share/replaygain_analysis/*.o \
   libFLAC.a -L$NL -L$L -logg -lm \
   -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
   > /dev/null 2> $K/t.trace
printf "  ld exit %s  size %s  undefined %s\n" "$?" \
  "$(stat -c%s $K/test_libFLAC.exe 2>/dev/null)" \
  "$(grep -c 'undefined reference' $K/t.trace)"
grep -oE "undefined reference to .[A-Za-z_0-9]+" $K/t.trace | sed 's/.*to .//' | sort -u | head -12 | sed 's/^/    /'

echo
echo "##### 4. deliver #####"
if [ -s $K/test_libFLAC.exe ]; then
  cp $K/test_libFLAC.exe /mnt/d/Downloads/flactest_warpos.exe
  printf "  %s bytes  copy matches: %s\n" \
    "$(stat -c%s /mnt/d/Downloads/flactest_warpos.exe)" \
    "$(cmp -s $K/test_libFLAC.exe /mnt/d/Downloads/flactest_warpos.exe && echo yes || echo NO)"
fi
