#!/bin/sh
export PATH=/gg/bin:$PATH
D=/mnt/d/tmp/wos-libs/libogg
O=$D/libogg-1.3.6
V=/mnt/d/tmp/wosstart
L=/gg/ppc-warpos/lib
NL=/gg/ppc-warpos/newlib/lib
INC=/gg/ppc-warpos/include
K=$D/keep
LD=/home/dennis/bu-ppc-install/bin/ppc-amigaos-ld
rm -rf $K/u $K/s; mkdir -p $K/u $K/s

echo "##### 1. headers: what changes #####"
for h in ogg.h os_types.h config_types.h; do
  i=$INC/ogg/$h; n=$O/include/ogg/$h
  [ -f "$n" ] || { printf "  %-16s not in the source tree\n" "$h"; continue; }
  if cmp -s "$i" "$n"; then printf "  %-16s identical (%s b) - no-op\n" "$h" "$(stat -c%s $i)"
  else printf "  %-16s %s -> %s bytes\n" "$h" "$(stat -c%s $i 2>/dev/null)" "$(stat -c%s $n)"; fi
done

echo
echo "##### 2. strip #####"
ppc-morphos-nm $O/libogg.a 2>/dev/null | awk 'NF==3 && $2!="U"{print $2" "$3}' | sort -u > $K/pre.glob
cp $O/libogg.a $K/S.a
ppc-morphos-strip --strip-debug $K/S.a 2>$K/strip.err
ppc-morphos-ranlib $K/S.a 2>>$K/strip.err
ppc-morphos-nm $K/S.a 2>/dev/null | awk 'NF==3 && $2!="U"{print $2" "$3}' | sort -u > $K/post.glob
printf "  %s -> %s bytes   globals %s -> %s   lost %s\n" \
  "$(stat -c%s $O/libogg.a)" "$(stat -c%s $K/S.a)" \
  "$(wc -l < $K/pre.glob)" "$(wc -l < $K/post.glob)" \
  "$(comm -23 $K/pre.glob $K/post.glob | wc -l)"

echo
echo "##### 3. strip proof #####"
( cd $K/u && ppc-morphos-ar x $O/libogg.a )
( cd $K/s && ppc-morphos-ar x $K/S.a )
bad=0; secs=0; mems=0
for f in $K/u/*.o; do
  m=$(basename $f); mems=$((mems+1))
  [ -f "$K/s/$m" ] || { printf "    MISSING %s\n" "$m"; bad=$((bad+1)); continue; }
  for sec in $(ppc-morphos-objdump -h "$f" 2>/dev/null | awk '$2 ~ /^\./ {print $2}' | sort -u); do
    case "$sec" in .stab|.stabstr|.debug*) continue ;; esac
    ppc-morphos-objcopy -O binary --only-section="$sec" "$f"      "$K/a.bin" 2>/dev/null
    ppc-morphos-objcopy -O binary --only-section="$sec" "$K/s/$m" "$K/b.bin" 2>/dev/null
    secs=$((secs+1))
    cmp -s "$K/a.bin" "$K/b.bin" || { printf "    MISMATCH %-12s %s\n" "$m" "$sec"; bad=$((bad+1)); }
  done
done
printf "  %s sections across %s members; mismatches: %s\n" "$secs" "$mems" "$bad"
[ "$bad" != "0" ] && { echo "  NOT installing"; exit 1; }

echo
echo "##### 4. install #####"
[ -f $NL/libogg.a.pre-fix ] || cp $NL/libogg.a $NL/libogg.a.pre-fix
for h in ogg.h os_types.h config_types.h; do
  [ -f $O/include/ogg/$h ] || continue
  [ -f $INC/ogg/$h ] && { [ -f $INC/ogg/$h.pre-fix ] || cp $INC/ogg/$h $INC/ogg/$h.pre-fix; }
  cp $O/include/ogg/$h $INC/ogg/$h
done
cp $K/S.a $NL/libogg.a
ls -l $NL/libogg.a* $INC/ogg/*.h* 2>/dev/null | awk '{printf "    %-50s %8s\n",$NF,$5}'
printf "  HA=%s LO=%s  debug=%s  symbols=%s\n" \
  "$(ppc-morphos-readelf -r $NL/libogg.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $NL/libogg.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)" \
  "$(ppc-morphos-objdump -h $NL/libogg.a 2>/dev/null | awk '$2 ~ /^\.(stab|stabstr|debug)/ { s += strtonum("0x" $3) } END { print s+0 }')" \
  "$(ppc-morphos-nm $NL/libogg.a 2>/dev/null | awk 'NF==3 && $2!="U"' | wc -l)"

echo
echo "##### 5. consumers still resolve? #####"
ppc-morphos-nm $NL/libogg.a 2>/dev/null | awk 'NF==3 && $2!="U"{print $3}' | sort -u > $K/inst.names
for lib in libFLAC libvorbisfile libvorbis libvorbisenc libSDL_mixer; do
  p=$NL/$lib.a; [ -f "$p" ] || continue
  miss=0; n=0
  for s in $(ppc-morphos-nm "$p" 2>/dev/null | awk '$1=="U" && $2 ~ /^ogg_/{print $2}' | sort -u); do
    n=$((n+1)); grep -qx "$s" $K/inst.names || { printf "    %s MISSING %s\n" "$lib" "$s"; miss=$((miss+1)); }
  done
  [ "$n" != "0" ] && printf "  %-16s needs %s, absent %s\n" "$lib" "$n" "$miss"
done

echo
echo "##### 6. relink both self-tests from the INSTALLED header and archive #####"
cd $O || exit 1
for t in bitwise framing; do
  ppc-morphos-gcc --specs=warpup -O2 -D_V_SELFTEST -c src/$t.c -o $K/r_$t.o 2>$K/r_$t.log
  printf "  %-8s compile exit %s errors %s   which header: %s\n" "$t" "$?" \
    "$(grep -c 'error:' $K/r_$t.log)" \
    "$(ppc-morphos-gcc --specs=warpup -O2 -D_V_SELFTEST -E src/$t.c 2>/dev/null | grep -oE '\"[^\"]*ogg/ogg\.h\"' | sort -u | head -1)"
done
$LD -s -o $K/r_bw.exe $V/wosstart68k.o $L/startupwos.o $K/r_bitwise.o \
   -L$NL -L$L -lm -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o > /dev/null 2>&1
$LD -s -o $K/r_fr.exe $V/wosstart68k.o $L/startupwos.o $K/r_framing.o $O/bitwise.o \
   -L$NL -L$L -lm -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o > /dev/null 2>&1
for p in "r_bw.exe oggbitwise_warpos.exe" "r_fr.exe oggframing_warpos.exe"; do
  set -- $p
  if cmp -s $K/$1 /mnt/d/Downloads/$2; then
    printf "  %-24s byte-identical to the binary you ran\n" "$2"
  else
    printf "  %-24s DIFFERS (%s / %s)\n" "$2" "$(stat -c%s $K/$1 2>/dev/null)" \
      "$(stat -c%s /mnt/d/Downloads/$2 2>/dev/null)"
  fi
done
