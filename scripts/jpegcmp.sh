#!/bin/sh
export PATH=/gg/bin:$PATH
D=/mnt/d/tmp/wos-libs/jpeg
rm -rf $D && mkdir -p $D
cd $D || exit 1

echo "##### 1. fetch v9f and v10 (tar.gz), plus the v10 zip for cross-checking #####"
for f in jpegsrc.v9f.tar.gz jpegsrc.v10.tar.gz jpegsr10.zip; do
  curl -sSL --max-time 300 -o $f https://www.ijg.org/files/$f
  printf "  %-22s exit %s  %s bytes\n" "$f" "$?" "$(stat -c%s $f 2>/dev/null)"
done
echo "  --- sha256, for the record (IJG publishes none) ---"
sha256sum jpegsrc.v9f.tar.gz jpegsrc.v10.tar.gz jpegsr10.zip | sed 's/^/  /'

echo
echo "##### 2. extract #####"
mkdir -p v9f v10 v10zip
tar -xzf jpegsrc.v9f.tar.gz -C v9f;  printf "  v9f  tar exit %s -> %s\n" "$?" "$(ls -1 v9f)"
tar -xzf jpegsrc.v10.tar.gz -C v10;  printf "  v10  tar exit %s -> %s\n" "$?" "$(ls -1 v10)"
unzip -q -o jpegsr10.zip -d v10zip 2>/dev/null; printf "  zip  exit %s -> %s\n" "$?" "$(ls -1 v10zip)"

A=$(ls -d v9f/*/ | head -1)
B=$(ls -d v10/*/ | head -1)
Z=$(ls -d v10zip/*/ 2>/dev/null | head -1)

echo
echo "##### 3. cross-check: does the v10 zip hold the same C sources as the v10 tarball? #####"
if [ -n "$Z" ]; then
  same=0; diff2=0
  for f in $(cd "$B" && ls *.c *.h 2>/dev/null); do
    if [ -f "$Z/$f" ]; then
      # the zip is CRLF; compare ignoring line endings
      if diff -q --strip-trailing-cr "$B/$f" "$Z/$f" >/dev/null 2>&1; then same=$((same+1)); else diff2=$((diff2+1)); printf "    DIFFERS %s\n" "$f"; fi
    else
      printf "    only in tarball: %s\n" "$f"
    fi
  done
  printf "  identical (ignoring CRLF): %s   differing: %s\n" "$same" "$diff2"
else
  echo "  zip did not extract"
fi

echo
echo "##### 4. the declared ABI version in each #####"
for h in /gg/ppc-warpos/include/jpeglib.h "$A/jpeglib.h" "$B/jpeglib.h"; do
  printf "  %-54s %s\n" "$h" \
    "$(grep -hE '#define JPEG_LIB_VERSION ' $h 2>/dev/null | head -1 | tr -s ' ')"
done

echo
echo "##### 5. struct sizes, measured by the compiler, not guessed #####"
probe() {	# $1 = include dir label, $2 = -I flags
  cat > /tmp/jp.c <<'CEOF'
#include <stdio.h>
#include <stdlib.h>
#include <jpeglib.h>
char probe_dec[sizeof(struct jpeg_decompress_struct)];
char probe_cmp[sizeof(struct jpeg_compress_struct)];
char probe_err[sizeof(struct jpeg_error_mgr)];
char probe_src[sizeof(struct jpeg_source_mgr)];
CEOF
  ppc-morphos-gcc --specs=warpup $2 -c /tmp/jp.c -o /tmp/jp.o 2>/tmp/jp.log
  if [ ! -f /tmp/jp.o ]; then
    printf "  %-22s COMPILE FAILED: %s\n" "$1" "$(grep -m1 error /tmp/jp.log)"
    return
  fi
  printf "  %-22s decompress=%s compress=%s error_mgr=%s source_mgr=%s\n" "$1" \
    "$(ppc-morphos-nm --print-size /tmp/jp.o 2>/dev/null | awk '$NF=="probe_dec"{print strtonum("0x" $2)}')" \
    "$(ppc-morphos-nm --print-size /tmp/jp.o 2>/dev/null | awk '$NF=="probe_cmp"{print strtonum("0x" $2)}')" \
    "$(ppc-morphos-nm --print-size /tmp/jp.o 2>/dev/null | awk '$NF=="probe_err"{print strtonum("0x" $2)}')" \
    "$(ppc-morphos-nm --print-size /tmp/jp.o 2>/dev/null | awk '$NF=="probe_src"{print strtonum("0x" $2)}')"
  rm -f /tmp/jp.o
}
probe "installed 9d" ""
cp /gg/ppc-warpos/include/jconfig.h "$A/jconfig.h" 2>/dev/null
cp /gg/ppc-warpos/include/jconfig.h "$B/jconfig.h" 2>/dev/null
probe "v9f" "-I$A"
probe "v10" "-I$B"

echo
echo "##### 6. public API: what each release exports from jpeglib.h #####"
for h in /gg/ppc-warpos/include/jpeglib.h "$A/jpeglib.h" "$B/jpeglib.h"; do
  printf "  %-54s EXTERN lines: %s\n" "$(basename $(dirname $h))/$(basename $h)" \
    "$(grep -c '^EXTERN' $h 2>/dev/null)"
done
grep -oE '^EXTERN\([^)]*\) [a-zA-Z_]+' /gg/ppc-warpos/include/jpeglib.h | awk '{print $2}' | sort -u > /tmp/j9d.sym
grep -oE '^EXTERN\([^)]*\) [a-zA-Z_]+' "$A/jpeglib.h" | awk '{print $2}' | sort -u > /tmp/j9f.sym
grep -oE '^EXTERN\([^)]*\) [a-zA-Z_]+' "$B/jpeglib.h" | awk '{print $2}' | sort -u > /tmp/j10.sym
printf "  9d declares %s, 9f %s, v10 %s\n" "$(wc -l < /tmp/j9d.sym)" "$(wc -l < /tmp/j9f.sym)" "$(wc -l < /tmp/j10.sym)"
echo "  --- in 9d but gone from 9f ---"
comm -23 /tmp/j9d.sym /tmp/j9f.sym | sed 's/^/    /'
echo "  --- in 9d but gone from v10 ---"
comm -23 /tmp/j9d.sym /tmp/j10.sym | sed 's/^/    /'
