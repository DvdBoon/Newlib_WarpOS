#!/bin/sh
export PATH=/gg/bin:$PATH
T=/mnt/d/tmp/wos-libs/libtiff/gz/tiff-4.7.2
K=/mnt/d/tmp/wos-libs/libtiff/keep
INC=/gg/ppc-warpos/include

echo "##### 1. are the six departed symbols public? #####"
for s in _TIFFDataSize _TIFFUInt64ToDouble _TIFFUInt64ToFloat _TIFFsetString lfind libport_dummy_function; do
  printf "  %-26s installed tiffio.h: %s   new tiffio.h: %s   new tif_dir.h: %s\n" "$s" \
    "$(grep -c "\b$s\b" $INC/tiffio.h 2>/dev/null)" \
    "$(grep -c "\b$s\b" $T/libtiff/tiffio.h 2>/dev/null)" \
    "$(grep -c "\b$s\b" $T/libtiff/tif_dir.h 2>/dev/null)"
done
echo "  --- where did libport's lfind come from? ---"
ls -1 $T/port/*.c 2>/dev/null | sed 's#.*/#    #'
grep -rn "libport_dummy_function" $T/port/*.c 2>/dev/null | head -3 | sed 's/^/    /'

echo
echo "##### 2. does ANY archive under /gg reference the six? #####"
found=0
for a in /gg/ppc-warpos/newlib/lib/*.a /gg/ppc-warpos/lib/*.a; do
  [ -f "$a" ] || continue
  b=$(basename "$a"); case "$b" in libtiff.a|libtiff.a.pre-fix) continue ;; esac
  for s in _TIFFDataSize _TIFFUInt64ToDouble _TIFFUInt64ToFloat _TIFFsetString lfind libport_dummy_function; do
    ppc-morphos-nm "$a" 2>/dev/null | awk -v s="$s" '$1=="U" && $2==s{print}' | grep -q . \
      && { printf "  %s references %s\n" "$b" "$s"; found=1; }
  done
done
[ "$found" = "0" ] && echo "  none of them is referenced by any other archive under /gg"

echo
echo "##### 3. build the C++ wrapper, since libtiffxx.a is installed #####"
cd $T/libtiff || exit 1
ppc-morphos-g++ --specs=warpup -O2 -I. -c tif_stream.cxx -o tif_stream.o 2>$K/cxx.log
rc=$?
printf "  compile exit: %s   errors: %s   warnings: %s\n" "$rc" \
  "$(grep -c 'error:' $K/cxx.log)" "$(grep -c 'warning:' $K/cxx.log)"
grep -E "error:" $K/cxx.log | head -6 | sed 's/^/    /'
if [ -f tif_stream.o ]; then
  ppc-morphos-ar rcs libtiffxx.a tif_stream.o 2>/dev/null
  ppc-morphos-ranlib libtiffxx.a 2>/dev/null
  printf "  new libtiffxx.a: %s bytes   installed: %s bytes\n" \
    "$(stat -c%s libtiffxx.a)" "$(stat -c%s /gg/ppc-warpos/newlib/lib/libtiffxx.a)"
  printf "  HA=%s LO=%s   T=%s\n" \
    "$(ppc-morphos-readelf -r libtiffxx.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
    "$(ppc-morphos-readelf -r libtiffxx.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)" \
    "$(ppc-morphos-nm libtiffxx.a 2>/dev/null | awk '$2=="T"' | wc -l)"
fi

echo
echo "##### 4. upstream's test images, for embedding #####"
ls -lS $T/test/images/*.tif* 2>/dev/null | tail -10 | awk '{printf "  %-50s %s bytes\n",$NF,$5}'
printf "  smallest few are the candidates; total images: %s\n" "$(ls -1 $T/test/images/* 2>/dev/null | wc -l)"
echo "  --- what formats are represented ---"
ls -1 $T/test/images/ | sed 's/\.[^.]*$//' | sed 's/-[0-9].*//' | sort -u | tr '\n' ' ' | fold -w 96 -s | sed 's/^/    /'
echo
