#!/bin/sh
# Relink the FLAC test exactly as the tested binary was linked, but resolving
# libFLAC from the INSTALLED archive, to tell a content difference from a
# link-order one.
export PATH=/gg/bin:$PATH
D=/mnt/d/tmp/wos-libs/flac
F=$D/flac-1.5.0
V=/mnt/d/tmp/wosstart
L=/gg/ppc-warpos/lib
NL=/gg/ppc-warpos/newlib/lib
INC=/gg/ppc-warpos/include
K=$D/keep
LD=/home/dennis/bu-ppc-install/bin/ppc-amigaos-ld
cd $F || exit 1

echo "##### 1. same object order and names, libFLAC from /gg #####"
rm -f $K/same.exe
$LD -s -o $K/same.exe $V/wosstart68k.o $L/startupwos.o \
   src/test_libFLAC/*.o src/test_libs_common/*.o src/share/grabbag/*.o \
   src/share/replaygain_analysis/*.o -L$NL -L$L -lFLAC -logg -lm \
   -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o > /dev/null 2> $K/same.err
printf "  ld exit %s  size %s  undefined %s\n" "$?" \
  "$(stat -c%s $K/same.exe 2>/dev/null)" "$(grep -c 'undefined reference' $K/same.err)"
printf "  byte-identical to the binary that passed: %s\n" \
  "$(cmp -s $K/same.exe /mnt/d/Downloads/flactest_warpos.exe && echo YES || echo no)"

echo
echo "##### 2. if it differs, where? #####"
if ! cmp -s $K/same.exe /mnt/d/Downloads/flactest_warpos.exe; then
  cmp -l $K/same.exe /mnt/d/Downloads/flactest_warpos.exe 2>/dev/null | wc -l | sed 's/^/  differing bytes: /'
  cmp -l $K/same.exe /mnt/d/Downloads/flactest_warpos.exe 2>/dev/null | head -5 | sed 's/^/    /'
fi

echo
echo "##### 3. the installed archive vs the one the test was built against #####"
printf "  local  libFLAC.a %s b  %s members\n" "$(stat -c%s $F/libFLAC.a)" "$(ppc-morphos-ar t $F/libFLAC.a | wc -l)"
printf "  installed        %s b  %s members\n" "$(stat -c%s $NL/libFLAC.a)" "$(ppc-morphos-ar t $NL/libFLAC.a | wc -l)"
rm -rf $K/c_loc $K/c_ins; mkdir -p $K/c_loc $K/c_ins
( cd $K/c_loc && ppc-morphos-ar x $F/libFLAC.a )
( cd $K/c_ins && ppc-morphos-ar x $NL/libFLAC.a )
same=0; diffsec=0
for f in $K/c_loc/*.o; do
  m=$(basename $f)
  for sec in $(ppc-morphos-objdump -h "$f" 2>/dev/null | awk '$2 ~ /^\./ {print $2}' | sort -u); do
    case "$sec" in .stab|.stabstr|.debug*) continue ;; esac
    ppc-morphos-objcopy -O binary --only-section="$sec" "$f" $K/x.bin 2>/dev/null
    ppc-morphos-objcopy -O binary --only-section="$sec" "$K/c_ins/$m" $K/y.bin 2>/dev/null
    if cmp -s $K/x.bin $K/y.bin; then same=$((same+1)); else diffsec=$((diffsec+1)); printf "    %s %s DIFFERS\n" "$m" "$sec"; fi
  done
done
printf "  sections identical %s   differing %s\n" "$same" "$diffsec"

echo
echo "##### 4. which FLAC headers does a compile pick up now? #####"
printf "  stream_decoder.h: %s\n" \
  "$(ppc-morphos-gcc --specs=warpup -O2 -I. -I$INC -Iinclude -Isrc/libFLAC/include -DHAVE_CONFIG_H \
      -E -H src/libFLAC/stream_decoder.c 2>&1 >/dev/null | grep -m1 'FLAC/stream_decoder.h' | tr -d '.')"
printf "  metadata.h      : %s\n" \
  "$(ppc-morphos-gcc --specs=warpup -O2 -I. -I$INC -Iinclude -Isrc/libFLAC/include -DHAVE_CONFIG_H \
      -E -H src/libFLAC/metadata_iterators.c 2>&1 >/dev/null | grep -m1 'FLAC/metadata.h' | tr -d '.')"
