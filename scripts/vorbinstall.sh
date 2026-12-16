#!/bin/sh
export PATH=/gg/bin:$PATH
D=/mnt/d/tmp/wos-libs/libvorbis
W=$D/libvorbis-1.3.7
V=/mnt/d/tmp/wosstart
L=/gg/ppc-warpos/lib
NL=/gg/ppc-warpos/newlib/lib
INC=/gg/ppc-warpos/include
K=$D/keep
LD=/home/dennis/bu-ppc-install/bin/ppc-amigaos-ld

echo "##### 1. headers #####"
for h in codec.h vorbisfile.h vorbisenc.h; do
  i=$INC/vorbis/$h; n=$W/include/vorbis/$h
  if cmp -s "$i" "$n"; then printf "  %-16s identical (%s b) - no-op\n" "$h" "$(stat -c%s $i)"
  else printf "  %-16s %s -> %s bytes\n" "$h" "$(stat -c%s $i 2>/dev/null)" "$(stat -c%s $n)"; fi
done

echo
echo "##### 2. strip all three, with the per-member proof #####"
total_sec=0; total_bad=0
for a in libvorbis libvorbisfile libvorbisenc; do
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
    [ -f "$K/s_$a/$m" ] || { bad=$((bad+1)); continue; }
    for sec in $(ppc-morphos-objdump -h "$f" 2>/dev/null | awk '$2 ~ /^\./ {print $2}' | sort -u); do
      case "$sec" in .stab|.stabstr|.debug*) continue ;; esac
      ppc-morphos-objcopy -O binary --only-section="$sec" "$f" "$K/a.bin" 2>/dev/null
      ppc-morphos-objcopy -O binary --only-section="$sec" "$K/s_$a/$m" "$K/b.bin" 2>/dev/null
      secs=$((secs+1))
      cmp -s "$K/a.bin" "$K/b.bin" || { printf "    MISMATCH %s %s %s\n" "$a" "$m" "$sec"; bad=$((bad+1)); }
    done
  done
  printf "  %-16s %8s -> %8s bytes  globals %s->%s lost %s  %s sections, %s mismatches\n" \
    "$a" "$(stat -c%s $W/$a.a)" "$(stat -c%s $K/$a.S.a)" \
    "$(wc -l < $K/$a.pre)" "$(wc -l < $K/$a.post)" "$lost" "$secs" "$bad"
  total_sec=$((total_sec+secs)); total_bad=$((total_bad+bad))
done
printf "  TOTAL %s sections, %s mismatches\n" "$total_sec" "$total_bad"
[ "$total_bad" != "0" ] && { echo "  NOT installing"; exit 1; }

echo
echo "##### 3. install #####"
for a in libvorbis libvorbisfile libvorbisenc; do
  [ -f $NL/$a.a.pre-fix ] || cp $NL/$a.a $NL/$a.a.pre-fix
  cp $K/$a.S.a $NL/$a.a
done
for h in codec.h vorbisfile.h vorbisenc.h; do
  [ -f $INC/vorbis/$h.pre-fix ] || cp $INC/vorbis/$h $INC/vorbis/$h.pre-fix
  cp $W/include/vorbis/$h $INC/vorbis/$h
done
ls -l $NL/libvorbis*.a* $INC/vorbis/*.h* 2>/dev/null | awk '{printf "    %-52s %8s\n",$NF,$5}'
for a in libvorbis libvorbisfile libvorbisenc; do
  printf "  %-16s HA=%s LO=%s debug=%s\n" "$a" \
    "$(ppc-morphos-readelf -r $NL/$a.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
    "$(ppc-morphos-readelf -r $NL/$a.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)" \
    "$(ppc-morphos-objdump -h $NL/$a.a 2>/dev/null | awk '$2 ~ /^\.(stab|stabstr|debug)/ { s += strtonum("0x" $3) } END { print s+0 }')"
done

echo
echo "##### 4. consumers #####"
ppc-morphos-nm $NL/libvorbis.a $NL/libvorbisfile.a $NL/libvorbisenc.a 2>/dev/null \
  | awk 'NF==3 && $2!="U"{print $3}' | sort -u > $K/inst.names
for lib in libSDL_mixer libFLAC; do
  p=$NL/$lib.a; [ -f "$p" ] || continue
  n=0; miss=0
  for s in $(ppc-morphos-nm "$p" 2>/dev/null | awk '$1=="U" && ($2 ~ /^vorbis_/ || $2 ~ /^ov_/){print $2}' | sort -u); do
    n=$((n+1)); grep -qx "$s" $K/inst.names || { printf "    %s MISSING %s\n" "$lib" "$s"; miss=$((miss+1)); }
  done
  printf "  %-16s needs %s, absent %s\n" "$lib" "$n" "$miss"
done

echo
echo "##### 5. relink the test from the installed archives #####"
cd $W || exit 1
for c in test util write_read; do
  ppc-morphos-gcc --specs=warpup -O2 -Itest -c test/$c.c -o $K/r_$c.o 2>$K/r_$c.log
done
printf "  compile errors: %s   which codec.h: %s\n" \
  "$(cat $K/r_*.log 2>/dev/null | grep -c 'error:')" \
  "$(ppc-morphos-gcc --specs=warpup -O2 -Itest -E test/test.c 2>/dev/null | grep -oE '\"[^\"]*vorbis/codec\.h\"' | sort -u | head -1)"
$LD -s -o $K/r_vt.exe $V/wosstart68k.o $L/startupwos.o \
   $K/r_test.o $K/r_util.o $K/r_write_read.o \
   -L$NL -L$L -lvorbisenc -lvorbis -logg -lm \
   -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o > /dev/null 2> $K/r_vt.trace
printf "  ld exit %s  size %s  undefined %s\n" "$?" \
  "$(stat -c%s $K/r_vt.exe 2>/dev/null)" "$(grep -c 'undefined reference' $K/r_vt.trace)"
if cmp -s $K/r_vt.exe /mnt/d/Downloads/vorbtest_warpos.exe; then
  echo "  byte-identical to the binary that passed all 528"
else
  printf "  DIFFERS (%s / %s)\n" "$(stat -c%s $K/r_vt.exe 2>/dev/null)" \
    "$(stat -c%s /mnt/d/Downloads/vorbtest_warpos.exe)"
fi
