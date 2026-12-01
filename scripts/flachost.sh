#!/bin/sh
D=/mnt/d/tmp/wos-libs/flac
F=$D/flac-1.5.0
O=/mnt/d/tmp/wos-libs/libogg/libogg-1.3.6
H=$D/host
rm -rf $H && mkdir -p $H/inc/ogg $H/obj
cd $F || exit 1

echo "##### 1. host libogg #####"
cp $O/include/ogg/ogg.h $O/include/ogg/os_types.h $O/include/ogg/config_types.h $H/inc/ogg/
gcc -O2 -I$H/inc -c $O/src/bitwise.c -o $H/obj/ob.o 2>$H/o.log
gcc -O2 -I$H/inc -c $O/src/framing.c -o $H/obj/of.o 2>>$H/o.log
ar rcs $H/libogg.a $H/obj/ob.o $H/obj/of.o 2>/dev/null
printf "  built: %s\n" "$([ -f $H/libogg.a ] && echo yes || echo NO)"

echo
echo "##### 2. host config.h: little-endian x86, same feature set #####"
cp config.h $H/config.h
sed -i 's|^# define WORDS_BIGENDIAN 1$|/* little endian host */|' $H/config.h
sed -i 's|^#define CPU_IS_BIG_ENDIAN 1$|#define CPU_IS_BIG_ENDIAN 0|' $H/config.h
sed -i 's|^#define CPU_IS_LITTLE_ENDIAN 0$|#define CPU_IS_LITTLE_ENDIAN 1|' $H/config.h
printf "  endianness now: %s\n" "$(grep -E 'CPU_IS_|WORDS_BIGENDIAN' $H/config.h | tr '\n' ' ')"

INCS="-I$H -Iinclude -Isrc/libFLAC/include -Isrc/test_libFLAC/include -Isrc/test_libs_common/include -Isrc/share -I$H/inc"

echo
echo "##### 3. build libFLAC and the test for the host #####"
: > $H/b.log
for c in src/libFLAC/*.c; do
  case "$c" in */flac_compat.c) continue ;; esac   # host has lstat/utimensat already
  gcc -O2 $INCS -DHAVE_CONFIG_H -c "$c" -o "$H/obj/L_$(basename ${c%.c}).o" >> $H/b.log 2>&1
done
for d in src/share/grabbag src/share/replaygain_analysis src/test_libs_common src/test_libFLAC; do
  for c in $d/*.c; do
    [ -f "$c" ] || continue
    gcc -O2 $INCS -DHAVE_CONFIG_H -c "$c" -o "$H/obj/T_$(basename ${c%.c}).o" >> $H/b.log 2>&1
  done
done
printf "  objects %s  errors %s\n" "$(ls -1 $H/obj/*.o | wc -l)" "$(grep -c 'error:' $H/b.log)"
grep "error:" $H/b.log | head -6 | sed 's/^/    /'
gcc -O2 -o $H/test_libFLAC $H/obj/T_*.o $H/obj/L_*.o $H/libogg.a -lm 2> $H/link.log
printf "  linked: %s\n" "$([ -x $H/test_libFLAC ] && echo yes || echo NO)"
grep -oE "undefined reference to .[A-Za-z_0-9]+" $H/link.log 2>/dev/null | sed 's/.*to .//' | sort -u | head -8 | sed 's/^/    /'

echo
echo "##### 4. run it #####"
if [ -x $H/test_libFLAC ]; then
  mkdir -p $H/run && cd $H/run
  timeout 900 $H/test_libFLAC > $H/out.txt 2>&1
  rc=$?
  printf "  exit code: %s   output lines: %s\n" "$rc" "$(wc -l < $H/out.txt)"
  echo "  --- the nine suite headers ---"
  grep -E "^\+\+\+ libFLAC unit test" $H/out.txt | sed 's/^/    /'
  echo "  --- tail ---"
  tail -6 $H/out.txt | sed 's/^/    /'
  printf "  any FAILED lines: %s\n" "$(grep -c -i 'FAILED' $H/out.txt)"
  grep -i FAILED $H/out.txt | head -4 | sed 's/^/    /'
fi
