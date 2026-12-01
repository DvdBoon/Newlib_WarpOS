#!/bin/sh
export PATH=/gg/bin:$PATH
D=/mnt/d/tmp/wos-libs/libmad
M=$D/libmad-0.15.1b
G=/mnt/d/tmp/gcctest
V=/mnt/d/tmp/wosstart
L=/gg/ppc-warpos/lib
NL=/gg/ppc-warpos/newlib/lib
OLD=$NL/libmad.a
K=$D/keep
mkdir -p $K
cd $M || exit 1

echo "##### 1. config.h for the TARGET #####"
cp config.h.in config.h
def() { sed -i "s|^#undef $1\$|#define $1 $2|" config.h; }
for p in HAVE_ASSERT_H HAVE_LIMITS_H HAVE_UNISTD_H HAVE_SYS_TYPES_H HAVE_FCNTL_H \
         HAVE_ERRNO_H HAVE_STDLIB_H HAVE_STRING_H HAVE_STRINGS_H HAVE_INTTYPES_H \
         HAVE_STDINT_H HAVE_MEMORY_H HAVE_SYS_STAT_H STDC_HEADERS NDEBUG \
         OPT_ACCURACY WORDS_BIGENDIAN; do
  def "$p" 1
done
def SIZEOF_INT 4; def SIZEOF_LONG 4; def SIZEOF_LONG_LONG 8
sed -i 's|^#undef PACKAGE$|#define PACKAGE "libmad"|; s|^#undef VERSION$|#define VERSION "0.15.1b"|' config.h
printf "  defined %s, still undef %s\n" \
  "$(grep -c '^#define' config.h)" "$(grep -c '^#undef' config.h)"
echo "  --- deliberately left undefined ---"
grep '^#undef' config.h | awk '{print $2}' | tr '\n' ' ' | fold -w 92 -s | sed 's/^/    /'
echo

echo
echo "##### 2. prove the values, as the libtiff lesson requires #####"
printf '#include "config.h"\nchar a[WORDS_BIGENDIAN == 1 ? 1 : -1];\nchar b[SIZEOF_INT == 4 ? 1 : -1];\nchar c[SIZEOF_LONG == 4 ? 1 : -1];\nchar d[SIZEOF_LONG_LONG == 8 ? 1 : -1];\nchar e[OPT_ACCURACY == 1 ? 1 : -1];\n' > /tmp/mc.c
ppc-morphos-gcc --specs=warpup -I. -c /tmp/mc.c -o /tmp/mc.o 2>/tmp/mc.log
if [ -f /tmp/mc.o ]; then
  echo "  WORDS_BIGENDIAN=1 SIZEOF_INT=4 SIZEOF_LONG=4 SIZEOF_LONG_LONG=8 OPT_ACCURACY=1: ALL HOLD"
else
  echo "  ASSERTION FAILED:"; grep -m3 error /tmp/mc.log | sed 's/^/    /'; exit 1
fi
echo "  --- and that sizeof really is what config.h claims ---"
printf '#include <stdio.h>\nchar a[sizeof(int)==4?1:-1];\nchar b[sizeof(long)==4?1:-1];\nchar c[sizeof(long long)==8?1:-1];\n' > /tmp/sz3.c
ppc-morphos-gcc --specs=warpup -c /tmp/sz3.c -o /tmp/sz3.o 2>/dev/null
printf "  compiler agrees: %s\n" "$([ -f /tmp/sz3.o ] && echo yes || echo NO)"

echo
echo "##### 3. build with FPM_PPC #####"
rm -f *.o libmad.a
: > $K/build.log
n=0
for c in *.c; do
  case "$c" in minimad.c) continue ;; esac
  ppc-morphos-gcc --specs=warpup -O2 -I. -DHAVE_CONFIG_H -DFPM_PPC \
    -c "$c" -o "${c%.c}.o" >> $K/build.log 2>&1
  n=$((n+1))
done
printf "  compiled %s, objects %s, errors %s, warnings %s\n" "$n" \
  "$(ls -1 *.o 2>/dev/null | wc -l)" \
  "$(grep -c 'error:' $K/build.log)" "$(grep -c 'warning:' $K/build.log)"
grep "error:" $K/build.log | head -10 | sed 's/^/    /'
grep "warning:" $K/build.log | head -10 | sed 's/^/    /'

echo
echo "##### 4. did the PowerPC assembly actually get used? #####"
printf "  mulhw/mullw in synth.o: %s   layer3.o: %s   fixed.o: %s\n" \
  "$(ppc-morphos-objdump -d synth.o 2>/dev/null | grep -cE 'mulhw|mullw')" \
  "$(ppc-morphos-objdump -d layer3.o 2>/dev/null | grep -cE 'mulhw|mullw')" \
  "$(ppc-morphos-objdump -d fixed.o 2>/dev/null | grep -cE 'mulhw|mullw')"
printf "  rotrwi/insrwi (the OPT_ACCURACY scale64 path) in synth.o: %s\n" \
  "$(ppc-morphos-objdump -d synth.o 2>/dev/null | grep -cE 'rotrwi|rlwinm|insrwi|rlwimi')"

echo
echo "##### 5. archive and compare #####"
ppc-morphos-ar rcs libmad.a *.o 2>/dev/null
ppc-morphos-ranlib libmad.a 2>/dev/null
printf "  new: %s bytes (%s members)   installed: %s bytes (%s members)\n" \
  "$(stat -c%s libmad.a)" "$(ppc-morphos-ar t libmad.a | wc -l)" \
  "$(stat -c%s $OLD)" "$(ppc-morphos-ar t $OLD | wc -l)"
printf "  new      HA=%s LO=%s\n" \
  "$(ppc-morphos-readelf -r libmad.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r libmad.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
printf "  installed HA=%s LO=%s\n" \
  "$(ppc-morphos-readelf -r $OLD 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $OLD 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
ppc-morphos-nm libmad.a 2>/dev/null | awk '$2=="T"{print $3}' | sort -u > $K/new.sym
ppc-morphos-nm $OLD     2>/dev/null | awk '$2=="T"{print $3}' | sort -u > $K/old.sym
printf "  symbols new %s, installed %s, lost %s, added %s\n" \
  "$(wc -l < $K/new.sym)" "$(wc -l < $K/old.sym)" \
  "$(comm -23 $K/old.sym $K/new.sym | wc -l)" "$(comm -13 $K/old.sym $K/new.sym | wc -l)"
comm -3 $K/old.sym $K/new.sym | head -10 | sed 's/^/    /'
echo "  --- libSDL_mixer's 20 mad symbols ---"
miss=0
for s in $(ppc-morphos-nm $NL/libSDL_mixer.a 2>/dev/null | awk '$1=="U" && $2 ~ /^mad_/{print $2}' | sort -u); do
  grep -qx "$s" $K/new.sym || { printf "    MISSING %s\n" "$s"; miss=$((miss+1)); }
done
printf "    absent from the new build: %s\n" "$miss"

echo
echo "##### 6. build and link the test #####"
ppc-morphos-gcc --specs=warpup -O2 -I$M -I$G -DHAVE_CONFIG_H -DFPM_PPC \
  -c $G/madtest.c -o $G/madtest.o 2>$G/madtest.log
printf "  compile exit %s  errors %s  warnings %s\n" "$?" \
  "$(grep -c 'error:' $G/madtest.log)" "$(grep -c 'warning:' $G/madtest.log)"
grep -E "error:|warning:" $G/madtest.log | head -10 | sed 's/^/    /'
rm -f $G/madtest.exe
$LD -s -o $G/madtest.exe $V/wosstart68k.o $L/startupwos.o $G/madtest.o \
   $M/libmad.a -L$NL -L$L -lm -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
   > $G/mt.out 2> $G/mt.trace
printf "  ld exit %s  size %s  undefined %s\n" "$?" \
  "$(stat -c%s $G/madtest.exe 2>/dev/null)" \
  "$(grep -c 'undefined reference' $G/mt.trace)"
grep 'undefined reference' $G/mt.trace | head -8 | sed 's/^/    /'
if [ -s $G/madtest.exe ]; then
  cp $G/madtest.exe /mnt/d/Downloads/madtest_warpos.exe
  printf "  delivered %s bytes; copy matches: %s\n" \
    "$(stat -c%s /mnt/d/Downloads/madtest_warpos.exe)" \
    "$(cmp -s $G/madtest.exe /mnt/d/Downloads/madtest_warpos.exe && echo yes || echo NO)"
fi
