#!/bin/sh
export PATH=/gg/bin:$PATH
T=/mnt/d/tmp/wos-libs/libtiff/gz/tiff-4.7.2
K=/mnt/d/tmp/wos-libs/libtiff/keep
cd $T/libtiff || exit 1

echo "##### 1. rebuild the header from the template, then fix the endian arm #####"
cp tif_config.h.in tif_config.h
def() { sed -i "s|^#undef $1\$|#define $1 $2|" tif_config.h; }
for p in "CCITT_SUPPORT:1" "CHECK_JPEG_YCBCR_SUBSAMPLING:1" \
         "HAVE_ASSERT_H:1" "HAVE_FCNTL_H:1" "HAVE_SYS_TYPES_H:1" "HAVE_UNISTD_H:1" \
         "HAVE_STRINGS_H:1" "HAVE_FSEEKO:1" "HAVE_GETOPT:1" "HAVE_SNPRINTF:1" \
         "HAVE_DECL_OPTARG:1" "SIZEOF_SIZE_T:4" \
         "STRIP_SIZE_DEFAULT:8192" "TIFF_MAX_DIR_COUNT:1048576" ; do
  def "${p%%:*}" "${p#*:}"
done
sed -i 's|^#undef PACKAGE$|#define PACKAGE "tiff"|' tif_config.h
sed -i 's|^#undef PACKAGE_NAME$|#define PACKAGE_NAME "LibTIFF Software"|' tif_config.h
sed -i 's|^#undef PACKAGE_TARNAME$|#define PACKAGE_TARNAME "tiff"|' tif_config.h
sed -i 's|^#undef PACKAGE_VERSION$|#define PACKAGE_VERSION "4.7.2"|' tif_config.h
sed -i 's|^#undef PACKAGE_STRING$|#define PACKAGE_STRING "LibTIFF Software 4.7.2"|' tif_config.h
sed -i 's|^#undef VERSION$|#define VERSION "4.7.2"|' tif_config.h

# the endian arm: "# undef WORDS_BIGENDIAN" followed by "# define WORDS_BIGENDIAN 0".
# Replace the undef with the correct value AND drop the overriding zero.
sed -i 's|^# undef WORDS_BIGENDIAN$|# define WORDS_BIGENDIAN 1|' tif_config.h
sed -i '/^# define WORDS_BIGENDIAN 0$/d' tif_config.h
printf '\n#define EXPECTED_JPEG_LIB_VERSION 100\n' >> tif_config.h

echo "  --- the arm now reads ---"
sed -n '/AC_APPLE_UNIVERSAL_BUILD/,/^#endif/p' tif_config.h | sed 's/^/    /'

echo
echo "##### 2. prove it with an assertion that fails the compile if wrong #####"
printf '#include "tif_config.h"\nchar be[WORDS_BIGENDIAN == 1 ? 1 : -1];\nchar sz[SIZEOF_SIZE_T == 4 ? 1 : -1];\nchar jv[EXPECTED_JPEG_LIB_VERSION == 100 ? 1 : -1];\n' > /tmp/be.c
ppc-morphos-gcc --specs=warpup -I. -c /tmp/be.c -o /tmp/be.o 2>/tmp/be.log
if [ -f /tmp/be.o ]; then
  echo "  WORDS_BIGENDIAN==1, SIZEOF_SIZE_T==4, EXPECTED_JPEG_LIB_VERSION==100: ALL HOLD"
else
  echo "  ASSERTION FAILED:"; grep -m3 error /tmp/be.log | sed 's/^/    /'; exit 1
fi
echo "  --- and no redefinition warning? ---"
printf "  warnings: %s\n" "$(grep -c warning /tmp/be.log)"
grep warning /tmp/be.log | head -3 | sed 's/^/    /'

echo
echo "##### 3. full rebuild #####"
rm -f *.o libtiff.a libtiffxx.a
SRC=$(cat $K/src.txt)
: > $K/build3.log
n=0
for c in $SRC; do
  case "$c" in *.c) ;; *) continue ;; esac
  case "$c" in tif_win32.c) continue ;; esac
  [ -f "$c" ] || continue
  ppc-morphos-gcc --specs=warpup -O2 -I. -c "$c" -o "${c%.c}.o" >> $K/build3.log 2>&1
  n=$((n+1))
done
printf "  compiled %s, objects %s, errors %s, warnings %s\n" "$n" \
  "$(ls -1 *.o 2>/dev/null | wc -l)" \
  "$(grep -c 'error:' $K/build3.log)" "$(grep -c 'warning:' $K/build3.log)"
grep -E "error:|warning:" $K/build3.log | head -10 | sed 's/^/    /'
ppc-morphos-ar rcs libtiff.a *.o 2>/dev/null
ppc-morphos-ranlib libtiff.a 2>/dev/null
ppc-morphos-g++ --specs=warpup -O2 -I. -c tif_stream.cxx -o /tmp/tif_stream.o 2>/dev/null
ppc-morphos-ar rcs libtiffxx.a /tmp/tif_stream.o 2>/dev/null
ppc-morphos-ranlib libtiffxx.a 2>/dev/null
printf "  libtiff.a %s bytes (%s members)  HA=%s LO=%s\n" \
  "$(stat -c%s libtiff.a)" "$(ppc-morphos-ar t libtiff.a | wc -l)" \
  "$(ppc-morphos-readelf -r libtiff.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r libtiff.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
printf "  libtiffxx.a %s bytes  T=%s\n" "$(stat -c%s libtiffxx.a)" \
  "$(ppc-morphos-nm libtiffxx.a 2>/dev/null | awk '$2=="T"' | wc -l)"
printf "  exported T: %s\n" "$(ppc-morphos-nm libtiff.a 2>/dev/null | awk '$2=="T"' | wc -l)"
