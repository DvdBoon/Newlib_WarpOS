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

echo "##### 1. with FLAC's own include set, is the POSIX branch on? #####"
printf '#include <errno.h>\n#include <stdio.h>\n#include <stdlib.h>\n#include <string.h>\n#include <stdarg.h>\n#include <sys/stat.h>\n#if defined(_POSIX_C_SOURCE) && (_POSIX_C_SOURCE >= 200809L)\nchar on[1];\n#else\nchar on[-1];\n#endif\n' > /tmp/pb2.c
ppc-morphos-gcc --specs=warpup -c /tmp/pb2.c -o /tmp/pb2.o 2>/dev/null
if [ -f /tmp/pb2.o ]; then
  echo "  TRUE after FLAC's includes -> timespec + utimensat, matching what the object needs"
else
  echo "  FALSE even with FLAC's includes - then something else selects utimensat"
  echo | ppc-morphos-gcc --specs=warpup -dM -E -include stdio.h - 2>/dev/null \
    | grep -E "_POSIX_C_SOURCE|__POSIX_VISIBLE" | sed 's/^/    /'
fi
rm -f /tmp/pb2.o

echo
echo "##### 2. compile the shim #####"
cp /mnt/d/tmp/flac_compat.c src/libFLAC/flac_compat.c
ppc-morphos-gcc --specs=warpup -O2 -I. -Iinclude -Isrc/libFLAC/include -DHAVE_CONFIG_H \
  -c src/libFLAC/flac_compat.c -o src/libFLAC/flac_compat.o 2>$K/compat.log
printf "  exit %s  errors %s  warnings %s\n" "$?" \
  "$(grep -c 'error:' $K/compat.log)" "$(grep -c 'warning:' $K/compat.log)"
grep -E "error:|warning:" $K/compat.log | head -8 | sed 's/^/    /'
printf "  it defines: %s\n" \
  "$(ppc-morphos-nm src/libFLAC/flac_compat.o 2>/dev/null | awk '$2=="T"{print $3}' | tr '\n' ' ')"
printf "  it needs:   %s\n" \
  "$(ppc-morphos-nm src/libFLAC/flac_compat.o 2>/dev/null | awk '$1=="U"{print $2}' | tr '\n' ' ')"

echo
echo "##### 3. rebuild the archive with the shim included #####"
ppc-morphos-ar rcs libFLAC.a src/libFLAC/*.o 2>/dev/null
ppc-morphos-ranlib libFLAC.a 2>/dev/null
printf "  libFLAC.a %s bytes, %s members, HA=%s LO=%s\n" \
  "$(stat -c%s libFLAC.a)" "$(ppc-morphos-ar t libFLAC.a | wc -l)" \
  "$(ppc-morphos-readelf -r libFLAC.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r libFLAC.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"

echo
echo "##### 4. does the metadata API link now? #####"
printf '#include <FLAC/metadata.h>\nint main(void){ FLAC__Metadata_SimpleIterator *i = FLAC__metadata_simple_iterator_new(); FLAC__metadata_simple_iterator_delete(i); return 0; }\n' > /tmp/fm.c
ppc-morphos-gcc --specs=warpup -O2 -Iinclude -c /tmp/fm.c -o /tmp/fm.o 2>/dev/null
$LD -s -o /tmp/fm.exe $V/wosstart68k.o $L/startupwos.o /tmp/fm.o \
   libFLAC.a -L$NL -L$L -logg -lm -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
   > /dev/null 2> /tmp/fm.trace
printf "  link exit %s  undefined refs %s\n" "$?" "$(grep -c 'undefined reference' /tmp/fm.trace)"
grep 'undefined reference' /tmp/fm.trace | head -6 | sed 's/^/    /'

echo
echo "##### 5. and the decoder path libSDL_mixer uses #####"
printf '#include <FLAC/stream_decoder.h>\nint main(void){ FLAC__StreamDecoder *d = FLAC__stream_decoder_new(); FLAC__stream_decoder_delete(d); return 0; }\n' > /tmp/fd.c
ppc-morphos-gcc --specs=warpup -O2 -Iinclude -c /tmp/fd.c -o /tmp/fd.o 2>/dev/null
$LD -s -o /tmp/fd.exe $V/wosstart68k.o $L/startupwos.o /tmp/fd.o \
   libFLAC.a -L$NL -L$L -logg -lm -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
   > /dev/null 2> /tmp/fd.trace
printf "  link exit %s  undefined refs %s  size %s\n" "$?" \
  "$(grep -c 'undefined reference' /tmp/fd.trace)" "$(stat -c%s /tmp/fd.exe 2>/dev/null)"
grep 'undefined reference' /tmp/fd.trace | head -6 | sed 's/^/    /'
