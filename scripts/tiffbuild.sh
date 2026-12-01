#!/bin/sh
export PATH=/gg/bin:$PATH
T=/mnt/d/tmp/wos-libs/libtiff/gz/tiff-4.7.2
OLD=/gg/ppc-warpos/newlib/lib/libtiff.a
K=/mnt/d/tmp/wos-libs/libtiff/keep
mkdir -p $K
cd $T/libtiff || exit 1

echo "##### 1. the source list, straight out of Makefile.am #####"
awk '/^libtiff_la_SOURCES[ \t]*=/{f=1} f{print; if ($0 !~ /\\[ \t]*$/) exit}' Makefile.am \
  | sed -e 's/^libtiff_la_SOURCES[ \t]*=//' -e 's/\\//g' | tr -s ' \t\n' ' ' > $K/src.txt
# Makefile.am:107-113 adds the IO backend conditionally, outside the base list:
#   if WIN32_IO ; libtiff_la_SOURCES += tif_win32.c ; else ; += tif_unix.c ; endif
printf " tif_unix.c" >> $K/src.txt
printf "  files listed (base + the conditional IO backend): %s\n" "$(wc -w < $K/src.txt)"
fold -w 96 -s $K/src.txt | sed 's/^/    /'
echo
echo "  --- any conditional additions elsewhere in Makefile.am? ---"
grep -nE "libtiff_la_SOURCES[ \t]*\+=|^if |^endif" Makefile.am | head -20 | sed 's/^/    /'

echo
echo "##### 2. which of those are win32-only, and is tif_unix.c in the list? #####"
for f in tif_unix.c tif_win32.c; do
  printf "  %-14s in the list: %s   file exists: %s\n" "$f" \
    "$(grep -cw "$f" $K/src.txt)" "$([ -f $f ] && echo yes || echo no)"
done

echo
echo "##### 3. compile #####"
SRC=$(cat $K/src.txt)
rm -f *.o libtiff.a
: > $K/build.log
n=0; skipped=""
for c in $SRC; do
  case "$c" in *.c) ;; *) continue ;; esac
  case "$c" in tif_win32.c) skipped="$skipped $c"; continue ;; esac
  [ -f "$c" ] || { skipped="$skipped $c(absent)"; continue; }
  ppc-morphos-gcc --specs=warpup -O2 -I. -c "$c" -o "${c%.c}.o" >> $K/build.log 2>&1
  n=$((n+1))
done
printf "  compiled %s, skipped:%s\n" "$n" "${skipped:- none}"
printf "  objects produced: %s\n" "$(ls -1 *.o 2>/dev/null | wc -l)"
printf "  errors: %s   warnings: %s\n" \
  "$(grep -c 'error:' $K/build.log)" "$(grep -c 'warning:' $K/build.log)"
echo "  --- every error ---"
grep "error:" $K/build.log | head -15 | sed 's/^/    /'
echo "  --- warnings, first 15 ---"
grep "warning:" $K/build.log | head -15 | sed 's/^/    /'

echo
echo "##### 4. archive #####"
[ "$(ls -1 *.o 2>/dev/null | wc -l)" = "0" ] && { echo "  nothing compiled"; exit 1; }
ppc-morphos-ar rcs libtiff.a *.o 2>$K/ar.log
ppc-morphos-ranlib libtiff.a 2>>$K/ar.log
[ -s $K/ar.log ] && head -3 $K/ar.log | sed 's/^/    /'
printf "  new 4.7.2: %s bytes, %s members\n" "$(stat -c%s libtiff.a)" "$(ppc-morphos-ar t libtiff.a | wc -l)"
printf "  old 4.1.0: %s bytes, %s members\n" "$(stat -c%s $OLD)" "$(ppc-morphos-ar t $OLD | wc -l)"
printf "  new      HA=%s LO=%s\n" \
  "$(ppc-morphos-readelf -r libtiff.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r libtiff.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
printf "  installed HA=%s LO=%s\n" \
  "$(ppc-morphos-readelf -r $OLD 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $OLD 2>/dev/null | grep -c R_PPC_ADDR16_LO)"

echo
echo "##### 5. symbols #####"
ppc-morphos-nm libtiff.a 2>/dev/null | awk '$2=="T"{print $3}' | sort -u > $K/new.sym
ppc-morphos-nm $OLD      2>/dev/null | awk '$2=="T"{print $3}' | sort -u > $K/old.sym
printf "  4.7.2: %s   4.1.0: %s\n" "$(wc -l < $K/new.sym)" "$(wc -l < $K/old.sym)"
echo "  --- in 4.1.0 but not 4.7.2 ---"
comm -23 $K/old.sym $K/new.sym | head -25 | sed 's/^/    /'
printf "    count: %s\n" "$(comm -23 $K/old.sym $K/new.sym | wc -l)"
echo "  --- new in 4.7.2 (first 15) ---"
comm -13 $K/old.sym $K/new.sym | head -15 | sed 's/^/    /'
printf "    count: %s\n" "$(comm -13 $K/old.sym $K/new.sym | wc -l)"

echo
echo "##### 6. does it reference the jpeg and zlib we installed? #####"
printf "  jpeg_* needed: %s\n" \
  "$(ppc-morphos-nm libtiff.a 2>/dev/null | awk '$1=="U" && $2 ~ /^jpeg_/{print $2}' | sort -u | wc -l)"
printf "  zlib needed:   %s\n" \
  "$(ppc-morphos-nm libtiff.a 2>/dev/null | awk '$1=="U" && $2 ~ /^(deflate|inflate|crc32|adler32)/{print $2}' | sort -u | tr '\n' ' ')"

echo
echo "##### 7. libSDL_image still resolves? #####"
a=/gg/ppc-warpos/newlib/lib/libSDL_image.a
miss=0; n=0
for s in $(ppc-morphos-nm "$a" 2>/dev/null | awk '$1=="U" && $2 ~ /^TIFF/{print $2}' | sort -u); do
  n=$((n+1)); grep -qx "$s" $K/new.sym || { printf "    MISSING %s\n" "$s"; miss=$((miss+1)); }
done
printf "  libSDL_image needs %s TIFF symbols, absent from 4.7.2: %s\n" "$n" "$miss"
