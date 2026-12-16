#!/bin/sh
# Strip, prove the strip changed no code, install, then relink the test from
# the installed copies and compare with the binary that was tested.
export PATH=/gg/bin:$PATH
D=/mnt/d/tmp/wos-libs/flac
W=$D/flac-1.5.0
V=/mnt/d/tmp/wosstart
L=/gg/ppc-warpos/lib
NL=/gg/ppc-warpos/newlib/lib
INC=/gg/ppc-warpos/include
K=$D/keep
LD=/home/dennis/bu-ppc-install/bin/ppc-amigaos-ld
ARCHIVES="libFLAC libFLAC++"
H_FLAC="all.h assert.h callback.h export.h format.h metadata.h ordinals.h stream_decoder.h stream_encoder.h"
H_FLACPP="all.h decoder.h encoder.h export.h metadata.h"
cd $W || exit 1

echo "##### 1. strip --strip-debug, with the per-member per-section proof #####"
: > $K/strip.err
total_sec=0; total_bad=0
for a in $ARCHIVES; do
  rm -rf $K/u_$a $K/s_$a; mkdir -p $K/u_$a $K/s_$a
  ppc-morphos-nm $W/$a.a 2>/dev/null | awk 'NF==3 && $2!="U"{print $2" "$3}' | sort -u > $K/$a.pre
  cp $W/$a.a $K/$a.S.a
  ppc-morphos-strip --strip-debug $K/$a.S.a 2>>$K/strip.err
  ppc-morphos-ranlib $K/$a.S.a 2>>$K/strip.err
  ppc-morphos-nm $K/$a.S.a 2>/dev/null | awk 'NF==3 && $2!="U"{print $2" "$3}' | sort -u > $K/$a.post
  lost=$(comm -23 $K/$a.pre $K/$a.post | wc -l)
  ( cd $K/u_$a && ppc-morphos-ar x $W/$a.a )
  ( cd $K/s_$a && ppc-morphos-ar x $K/$a.S.a )
  bad=0; secs=0
  for f in $K/u_$a/*.o; do
    m=$(basename $f)
    [ -f "$K/s_$a/$m" ] || { printf "    MEMBER LOST %s %s\n" "$a" "$m"; bad=$((bad+1)); continue; }
    for sec in $(ppc-morphos-objdump -h "$f" 2>/dev/null | awk '$2 ~ /^\./ {print $2}' | sort -u); do
      case "$sec" in .stab|.stabstr|.debug*) continue ;; esac
      ppc-morphos-objcopy -O binary --only-section="$sec" "$f" "$K/a.bin" 2>/dev/null
      ppc-morphos-objcopy -O binary --only-section="$sec" "$K/s_$a/$m" "$K/b.bin" 2>/dev/null
      secs=$((secs+1))
      cmp -s "$K/a.bin" "$K/b.bin" || { printf "    MISMATCH %s %s %s\n" "$a" "$m" "$sec"; bad=$((bad+1)); }
    done
  done
  printf "  %-11s %8s -> %8s b  globals %s->%s lost %s  %s sections, %s mismatches\n" \
    "$a" "$(stat -c%s $W/$a.a)" "$(stat -c%s $K/$a.S.a)" \
    "$(wc -l < $K/$a.pre)" "$(wc -l < $K/$a.post)" "$lost" "$secs" "$bad"
  total_sec=$((total_sec+secs)); total_bad=$((total_bad+bad))
done
printf "  TOTAL %s sections compared, %s mismatches\n" "$total_sec" "$total_bad"
[ -s $K/strip.err ] && { echo "  strip/ranlib wrote to stderr:"; sed 's/^/    /' $K/strip.err; }
[ "$total_bad" != "0" ] && { echo "  NOT installing"; exit 1; }

echo
echo "##### 2. install, keeping a .pre-fix of whatever is replaced #####"
for a in $ARCHIVES; do
  [ -f $NL/$a.a.pre-fix ] || cp $NL/$a.a $NL/$a.a.pre-fix
  cp $K/$a.S.a $NL/$a.a
done
for h in $H_FLAC; do
  [ -f $INC/FLAC/$h.pre-fix ] || cp $INC/FLAC/$h $INC/FLAC/$h.pre-fix
  cp $W/include/FLAC/$h $INC/FLAC/$h
done
for h in $H_FLACPP; do
  [ -f $INC/FLAC++/$h.pre-fix ] || cp $INC/FLAC++/$h $INC/FLAC++/$h.pre-fix
  cp $W/include/FLAC++/$h $INC/FLAC++/$h
done
for a in $ARCHIVES; do
  printf "  %-11s %8s b  %2s members  HA=%s LO=%s  debug bytes=%s\n" "$a" \
    "$(stat -c%s $NL/$a.a)" "$(ppc-morphos-ar t $NL/$a.a | wc -l)" \
    "$(ppc-morphos-readelf -r $NL/$a.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
    "$(ppc-morphos-readelf -r $NL/$a.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)" \
    "$(ppc-morphos-objdump -h $NL/$a.a 2>/dev/null | awk '$2 ~ /^\.(stab|stabstr|debug)/ { s += strtonum("0x" $3) } END { print s+0 }')"
done
printf "  headers installed: FLAC %s of %s identical to source, FLAC++ %s of %s\n" \
  "$(n=0; for h in $H_FLAC; do cmp -s $INC/FLAC/$h $W/include/FLAC/$h && n=$((n+1)); done; echo $n)" \
  "$(echo $H_FLAC | wc -w)" \
  "$(n=0; for h in $H_FLACPP; do cmp -s $INC/FLAC++/$h $W/include/FLAC++/$h && n=$((n+1)); done; echo $n)" \
  "$(echo $H_FLACPP | wc -w)"

echo
echo "##### 3. the ten symbols libSDL_mixer.a actually imports #####"
ppc-morphos-nm $NL/libFLAC.a 2>/dev/null | awk 'NF==3 && $2!="U"{print $3}' | sort -u > $K/inst.names
n=0; miss=0
for s in $(ppc-morphos-nm $NL/libSDL_mixer.a 2>/dev/null | awk '$1=="U" && $2 ~ /^FLAC__/{print $2}' | sort -u); do
  n=$((n+1)); grep -qx "$s" $K/inst.names || { printf "    MISSING %s\n" "$s"; miss=$((miss+1)); }
done
printf "  needs %s, absent %s\n" "$n" "$miss"

echo
echo "##### 4. relink the test against the installed header tree and archive #####"
INCS="-I. -I$INC -Iinclude -Isrc/libFLAC/include -Isrc/test_libFLAC/include -Isrc/test_libs_common/include -Isrc/share"
rm -f $K/r_*.o
: > $K/r.log
for d in src/share/grabbag src/share/replaygain_analysis src/test_libs_common src/test_libFLAC; do
  for c in $d/*.c; do
    [ -f "$c" ] || continue
    ppc-morphos-gcc --specs=warpup -O2 $INCS -DHAVE_CONFIG_H -c "$c" \
      -o "$K/r_$(echo $d | tr / _)_$(basename ${c%.c}).o" >> $K/r.log 2>&1
  done
done
printf "  objects %s  errors %s   FLAC/format.h came from: %s\n" \
  "$(ls -1 $K/r_*.o 2>/dev/null | wc -l)" "$(grep -c 'error:' $K/r.log)" \
  "$(ppc-morphos-gcc --specs=warpup $INCS -DHAVE_CONFIG_H -E src/test_libFLAC/main.c 2>/dev/null \
      | grep -oE '"[^"]*FLAC/format\.h"' | sort -u | head -1)"
grep 'error:' $K/r.log | head -5 | sed 's/^/    /'
rm -f $K/r_test.exe
$LD -s -o $K/r_test.exe $V/wosstart68k.o $L/startupwos.o $K/r_*.o \
   -L$NL -L$L -lFLAC -logg -lm \
   -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o > /dev/null 2> $K/r.trace
printf "  ld exit %s  size %s  undefined %s\n" "$?" \
  "$(stat -c%s $K/r_test.exe 2>/dev/null)" "$(grep -c 'undefined reference' $K/r.trace)"
grep -m3 'undefined reference' $K/r.trace | sed 's/^/    /'
if cmp -s $K/r_test.exe /mnt/d/Downloads/flactest_warpos.exe; then
  echo "  byte-identical to the binary that was tested on hardware"
else
  printf "  DIFFERS (%s vs %s) - compare before trusting the install\n" \
    "$(stat -c%s $K/r_test.exe 2>/dev/null)" \
    "$(stat -c%s /mnt/d/Downloads/flactest_warpos.exe 2>/dev/null)"
fi
