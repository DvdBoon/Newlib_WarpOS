#!/bin/sh
export PATH=/gg/bin:$PATH
D=/mnt/d/tmp/wos-libs/libvorbis
W=$D/libvorbis-1.3.7
NL=/gg/ppc-warpos/newlib/lib
INC=/gg/ppc-warpos/include
K=$D/keep
mkdir -p $K
cd $W || exit 1

echo "##### 1. what does the build need from config.h? #####"
printf "  lib sources including config.h: %s of %s\n" \
  "$(grep -l 'config\.h' lib/*.c 2>/dev/null | wc -l)" "$(ls -1 lib/*.c | wc -l)"
grep -ohE "defined\(([A-Z_0-9]+)\)|# *if(n?def)? +([A-Z_0-9]+)" lib/*.c lib/*.h 2>/dev/null \
  | grep -oE "[A-Z_][A-Z_0-9]+" | sort | uniq -c | sort -rn | head -14 | sed 's/^/  /'
printf "  '# undef' with a space in config.h.in: %s\n" \
  "$(grep -cE '^#[ \t]+undef' config.h.in 2>/dev/null)"

echo
echo "##### 2. generate config.h #####"
cp config.h.in config.h
def() { sed -i "s|^#undef $1\$|#define $1 $2|" config.h; }
for p in HAVE_ALLOCA_H HAVE_DLFCN_H HAVE_INTTYPES_H HAVE_MEMORY_H HAVE_STDINT_H \
         HAVE_STDLIB_H HAVE_STRINGS_H HAVE_STRING_H HAVE_SYS_STAT_H HAVE_SYS_TYPES_H \
         HAVE_UNISTD_H STDC_HEADERS; do
  def "$p" 1
done
sed -i 's|^#undef PACKAGE$|#define PACKAGE "libvorbis"|; s|^#undef VERSION$|#define VERSION "1.3.7"|' config.h
printf "  defined %s, still undef %s\n" \
  "$(grep -c '^#define' config.h)" "$(grep -c '^#undef' config.h)"
printf '#include "config.h"\nchar a[HAVE_STDINT_H==1?1:-1];\n' > /tmp/vc.c
ppc-morphos-gcc --specs=warpup -I. -c /tmp/vc.c -o /tmp/vc.o 2>/tmp/vc.log
printf "  assertion holds: %s\n" "$([ -f /tmp/vc.o ] && echo yes || echo NO)"

echo
echo "##### 3. what does lib/os.h decide for this target? #####"
grep -nE "__powerpc|_BIG_ENDIAN|BYTE_ORDER|ppc|VORBIS_FPU" lib/os.h | head -14 | sed 's/^/  /'

echo
echo "##### 4. build the three libraries #####"
VSRC="mdct smallft block envelope window lsp lpc analysis synthesis psy info floor1 floor0 res0 mapping0 registry codebook sharedbook lookup bitrate"
rm -f lib/*.o libvorbis.a libvorbisfile.a libvorbisenc.a
: > $K/build.log
for b in $VSRC; do
  ppc-morphos-gcc --specs=warpup -O2 -I. -Ilib -Iinclude \
    -c lib/$b.c -o lib/$b.o >> $K/build.log 2>&1
done
for b in vorbisfile vorbisenc; do
  ppc-morphos-gcc --specs=warpup -O2 -I. -Ilib -Iinclude \
    -c lib/$b.c -o lib/$b.o >> $K/build.log 2>&1
done
printf "  objects %s  errors %s  warnings %s\n" "$(ls -1 lib/*.o 2>/dev/null | wc -l)" \
  "$(grep -c 'error:' $K/build.log)" "$(grep -c 'warning:' $K/build.log)"
grep "error:" $K/build.log | head -10 | sed 's/^/    /'
grep "warning:" $K/build.log | head -8 | sed 's/^/    /'

OBJ=""
for b in $VSRC; do OBJ="$OBJ lib/$b.o"; done
ppc-morphos-ar rcs libvorbis.a $OBJ 2>/dev/null
ppc-morphos-ar rcs libvorbisfile.a lib/vorbisfile.o 2>/dev/null
ppc-morphos-ar rcs libvorbisenc.a lib/vorbisenc.o 2>/dev/null
for a in libvorbis libvorbisfile libvorbisenc; do
  ppc-morphos-ranlib $a.a 2>/dev/null
  printf "  %-16s %8s bytes  %3s members  %4s syms  HA=%s LO=%s   (installed %s, HA=%s LO=%s)\n" \
    "$a" "$(stat -c%s $a.a)" "$(ppc-morphos-ar t $a.a | wc -l)" \
    "$(ppc-morphos-nm $a.a 2>/dev/null | awk 'NF==3 && $2!="U"' | wc -l)" \
    "$(ppc-morphos-readelf -r $a.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
    "$(ppc-morphos-readelf -r $a.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)" \
    "$(stat -c%s $NL/$a.a)" \
    "$(ppc-morphos-readelf -r $NL/$a.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
    "$(ppc-morphos-readelf -r $NL/$a.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
done

echo
echo "##### 5. symbols against the installed set #####"
for a in libvorbis libvorbisfile libvorbisenc; do
  ppc-morphos-nm $a.a 2>/dev/null | awk 'NF==3 && $2!="U"{print $3}' | sort -u > $K/$a.new
  ppc-morphos-nm $NL/$a.a 2>/dev/null | awk 'NF==3 && $2!="U"{print $3}' | sort -u > $K/$a.old
  printf "  %-16s new %s  installed %s  lost %s  added %s\n" "$a" \
    "$(wc -l < $K/$a.new)" "$(wc -l < $K/$a.old)" \
    "$(comm -23 $K/$a.old $K/$a.new | wc -l)" "$(comm -13 $K/$a.old $K/$a.new | wc -l)"
  comm -23 $K/$a.old $K/$a.new | head -6 | sed 's/^/      lost: /'
done

echo
echo "##### 6. does it reference the ogg installed today? #####"
printf "  ogg_* needed by libvorbis: %s\n" \
  "$(ppc-morphos-nm libvorbis.a 2>/dev/null | awk '$1=="U" && $2 ~ /^ogg_/{print $2}' | sort -u | wc -l)"
printf "  all resolvable against the installed libogg: %s\n" \
  "$(ppc-morphos-nm $NL/libogg.a 2>/dev/null | awk 'NF==3 && $2!="U"{print $3}' | sort -u > $K/ogg.n; \
     miss=0; for s in $(ppc-morphos-nm libvorbis.a libvorbisfile.a libvorbisenc.a 2>/dev/null | awk '$1=="U" && $2 ~ /^ogg_/{print $2}' | sort -u); do grep -qx "$s" $K/ogg.n || miss=$((miss+1)); done; echo "$miss missing")"
