#!/bin/sh
export PATH=/gg/bin:$PATH
P=/mnt/d/tmp/wos-libs/libpng/sf_gz/libpng-1.6.59
OLD=/gg/ppc-warpos/newlib/lib/libpng.a
K=/mnt/d/tmp/wos-libs/libpng/keep
mkdir -p $K
cd $P || exit 1

echo "##### 1. how does libpng USE PNG_ZLIB_VERNUM? #####"
grep -rn "PNG_ZLIB_VERNUM" *.c *.h 2>/dev/null | sed 's/^/  /'

echo
echo "##### 2. install the prebuilt config, with the real zlib version #####"
cp scripts/pnglibconf.h.prebuilt pnglibconf.h
printf "  zlib we build against: %s\n" "$(grep '#define ZLIB_VERNUM' /gg/ppc-warpos/include/zlib.h)"
sed -i 's|^#define PNG_ZLIB_VERNUM 0 /\* unknown \*/|#define PNG_ZLIB_VERNUM 0x1400|' pnglibconf.h
grep -n "PNG_ZLIB_VERNUM" pnglibconf.h | sed 's/^/  now: /'

echo
echo "##### 3. compile the 15 library sources #####"
OBJS="png.o pngerror.o pngget.o pngmem.o pngpread.o pngread.o pngrio.o pngrtran.o pngrutil.o pngset.o pngtrans.o pngwio.o pngwrite.o pngwutil.o pngwtran.o"
rm -f *.o libpng.a
: > $K/build.log
for o in $OBJS; do
  c="${o%.o}.c"
  ppc-morphos-gcc --specs=warpup -O2 -I. -c "$c" -o "$o" >> $K/build.log 2>&1
done
printf "  objects produced: %s of 15\n" "$(ls -1 *.o 2>/dev/null | wc -l)"
printf "  errors: %s   warnings: %s\n" \
  "$(grep -c 'error:' $K/build.log)" "$(grep -c 'warning:' $K/build.log)"
echo "  --- every error ---"
grep "error:" $K/build.log | head -12 | sed 's/^/    /'
echo "  --- every warning ---"
grep "warning:" $K/build.log | head -20 | sed 's/^/    /'

echo
echo "##### 4. archive it #####"
ppc-morphos-ar rcs libpng.a $OBJS 2>$K/ar.log
ppc-morphos-ranlib libpng.a 2>>$K/ar.log
[ -s $K/ar.log ] && head -5 $K/ar.log | sed 's/^/    /'
if [ ! -f libpng.a ]; then echo "  NOT BUILT"; exit 1; fi
printf "  new: %s bytes   installed: %s bytes\n" "$(stat -c%s libpng.a)" "$(stat -c%s $OLD)"
printf "  new      HA=%s LO=%s\n" \
  "$(ppc-morphos-readelf -r libpng.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r libpng.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
printf "  installed HA=%s LO=%s\n" \
  "$(ppc-morphos-readelf -r $OLD 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $OLD 2>/dev/null | grep -c R_PPC_ADDR16_LO)"

echo
echo "##### 5. exported symbols, new against installed 1.6.37 #####"
ppc-morphos-nm libpng.a 2>/dev/null | awk '$2=="T"{print $3}' | sort -u > $K/new.sym
ppc-morphos-nm $OLD     2>/dev/null | awk '$2=="T"{print $3}' | sort -u > $K/old.sym
printf "  new: %s   installed: %s\n" "$(wc -l < $K/new.sym)" "$(wc -l < $K/old.sym)"
echo "  --- in 1.6.37 but NOT in 1.6.59 (would break existing users) ---"
comm -23 $K/old.sym $K/new.sym | sed 's/^/    /'
n=$(comm -23 $K/old.sym $K/new.sym | wc -l)
[ "$n" = "0" ] && echo "    nothing lost"
echo "  --- new in 1.6.59 ---"
comm -13 $K/old.sym $K/new.sym | head -20 | sed 's/^/    /'
m=$(comm -13 $K/old.sym $K/new.sym | wc -l)
printf "    (%s new symbols in total)\n" "$m"

echo
echo "##### 6. does it reference the zlib we installed? #####"
for f in png.o pngrutil.o pngwutil.o; do
  printf "  %-14s undefined z* symbols: %s\n" "$f" \
    "$(ppc-morphos-nm $f 2>/dev/null | awk '$1=="U" && $2 ~ /^(deflate|inflate|crc32|adler32|zlib|z)/ {print $2}' | tr '\n' ' ')"
done
