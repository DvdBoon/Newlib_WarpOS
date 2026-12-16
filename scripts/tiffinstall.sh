#!/bin/sh
export PATH=/gg/bin:$PATH
T=/mnt/d/tmp/wos-libs/libtiff/gz/tiff-4.7.2/libtiff
G=/mnt/d/tmp/gcctest
V=/mnt/d/tmp/wosstart
L=/gg/ppc-warpos/lib
NL=/gg/ppc-warpos/newlib/lib
INC=/gg/ppc-warpos/include
K=/mnt/d/tmp/wos-libs/libtiff/keep
LD=/home/dennis/bu-ppc-install/bin/ppc-amigaos-ld
rm -rf $K/u $K/s; mkdir -p $K/u $K/s

echo "##### 1. headers: which exist, which change #####"
for h in tiffio.h tiff.h tiffconf.h tiffvers.h tiffio.hxx; do
  i=$INC/$h; n=$T/$h
  [ -f "$n" ] || { printf "  %-12s not in the source tree\n" "$h"; continue; }
  if [ ! -f "$i" ]; then printf "  %-12s NEW (%s bytes)\n" "$h" "$(stat -c%s $n)"
  elif cmp -s "$i" "$n"; then printf "  %-12s identical (%s b) - no-op\n" "$h" "$(stat -c%s $i)"
  else printf "  %-12s %s -> %s bytes\n" "$h" "$(stat -c%s $i)" "$(stat -c%s $n)"; fi
done
printf "  tif_config.h is a private build header and was never installed: %s\n" \
  "$([ -f $INC/tif_config.h ] && echo 'present?!' || echo 'correct, absent')"

echo
echo "##### 2. strip both archives #####"
for lib in libtiff libtiffxx; do
  ppc-morphos-nm $T/$lib.a 2>/dev/null | awk '$2=="T"||$2=="D"||$2=="B"||$2=="R"{print $2" "$3}' | sort -u > $K/$lib.pre
  cp $T/$lib.a $K/$lib.S.a
  ppc-morphos-strip --strip-debug $K/$lib.S.a 2>>$K/strip.err
  ppc-morphos-ranlib $K/$lib.S.a 2>>$K/strip.err
  ppc-morphos-nm $K/$lib.S.a 2>/dev/null | awk '$2=="T"||$2=="D"||$2=="B"||$2=="R"{print $2" "$3}' | sort -u > $K/$lib.post
  printf "  %-12s %s -> %s bytes   globals %s -> %s   lost %s\n" "$lib" \
    "$(stat -c%s $T/$lib.a)" "$(stat -c%s $K/$lib.S.a)" \
    "$(wc -l < $K/$lib.pre)" "$(wc -l < $K/$lib.post)" \
    "$(comm -23 $K/$lib.pre $K/$lib.post | wc -l)"
done

echo
echo "##### 3. strip proof on libtiff: every member, every section #####"
( cd $K/u && ppc-morphos-ar x $T/libtiff.a )
( cd $K/s && ppc-morphos-ar x $K/libtiff.S.a )
bad=0; secs=0; mems=0
for f in $K/u/*.o; do
  m=$(basename $f); mems=$((mems+1))
  [ -f "$K/s/$m" ] || { printf "    MISSING %s\n" "$m"; bad=$((bad+1)); continue; }
  for sec in $(ppc-morphos-objdump -h "$f" 2>/dev/null | awk '$2 ~ /^\./ {print $2}' | sort -u); do
    case "$sec" in .stab|.stabstr|.debug*) continue ;; esac
    ppc-morphos-objcopy -O binary --only-section="$sec" "$f"      "$K/a.bin" 2>/dev/null
    ppc-morphos-objcopy -O binary --only-section="$sec" "$K/s/$m" "$K/b.bin" 2>/dev/null
    secs=$((secs+1))
    cmp -s "$K/a.bin" "$K/b.bin" || { printf "    MISMATCH %-16s %s\n" "$m" "$sec"; bad=$((bad+1)); }
  done
done
printf "  %s sections across %s members; mismatches: %s\n" "$secs" "$mems" "$bad"
[ "$bad" != "0" ] && { echo "  NOT installing"; exit 1; }

echo
echo "##### 4. install, with backups #####"
for lib in libtiff libtiffxx; do
  [ -f $NL/$lib.a.pre-fix ] || cp $NL/$lib.a $NL/$lib.a.pre-fix 2>/dev/null
  cp $K/$lib.S.a $NL/$lib.a
done
for h in tiffio.h tiff.h tiffconf.h tiffvers.h tiffio.hxx; do
  [ -f $T/$h ] || continue
  [ -f $INC/$h ] && { [ -f $INC/$h.pre-fix ] || cp $INC/$h $INC/$h.pre-fix; }
  cp $T/$h $INC/$h
done
ls -l $NL/libtiff.a* $NL/libtiffxx.a* $INC/tiff*.h* 2>/dev/null | awk '{printf "    %-48s %8s\n",$NF,$5}'
printf "  libtiff.a   HA=%s LO=%s  debug=%s  T=%s\n" \
  "$(ppc-morphos-readelf -r $NL/libtiff.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $NL/libtiff.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)" \
  "$(ppc-morphos-objdump -h $NL/libtiff.a 2>/dev/null | awk '$2 ~ /^\.(stab|stabstr|debug)/ { s += strtonum("0x" $3) } END { print s+0 }')" \
  "$(ppc-morphos-nm $NL/libtiff.a 2>/dev/null | awk '$2=="T"' | wc -l)"
printf "  installed header version: %s\n" \
  "$(grep -hoE '4\.7\.2' $INC/tiffvers.h | head -1)"

echo
echo "##### 5. libSDL_image still resolves against the installed copy #####"
ppc-morphos-nm $NL/libtiff.a 2>/dev/null | awk '$2=="T"{print $3}' | sort -u > $K/inst.sym
miss=0; n=0
for s in $(ppc-morphos-nm $NL/libSDL_image.a 2>/dev/null | awk '$1=="U" && $2 ~ /^TIFF/{print $2}' | sort -u); do
  n=$((n+1)); grep -qx "$s" $K/inst.sym || { printf "    MISSING %s\n" "$s"; miss=$((miss+1)); }
done
printf "  libSDL_image needs %s TIFF symbols, absent: %s\n" "$n" "$miss"

echo
echo "##### 6. relink the test from the INSTALLED header and archive #####"
ppc-morphos-gcc --specs=warpup -O2 -I$G -c $G/tifftest.c -o $K/tt.o 2>$K/tt.clog
printf "  compile exit %s  errors %s  warnings %s\n" "$?" \
  "$(grep -c 'error:' $K/tt.clog)" "$(grep -c 'warning:' $K/tt.clog)"
grep "error:" $K/tt.clog | head -3 | sed 's/^/    /'
echo "  --- which headers, with only -I for the vector? ---"
ppc-morphos-gcc --specs=warpup -O2 -I$G -E $G/tifftest.c 2>/dev/null \
  | grep -oE '"[^"]*tiff[a-z]*\.h"' | sort -u | sed 's/^/    /'
$LD -s -o $K/tt.exe $V/wosstart68k.o $L/startupwos.o $K/tt.o \
   -L$NL -L$L -ltiff -ljpeg -lz -lm -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
   > $K/tt.lout 2> $K/tt.ltrace
printf "  ld exit %s  size %s  undefined %s\n" "$?" \
  "$(stat -c%s $K/tt.exe 2>/dev/null)" "$(grep -c 'undefined reference' $K/tt.ltrace)"
grep 'undefined reference' $K/tt.ltrace | head -5 | sed 's/^/    /'
if cmp -s $K/tt.exe /mnt/d/Downloads/tifftest_warpos.exe; then
  echo "  byte-identical to the binary that scored 1023"
else
  printf "  DIFFERS (%s / %s bytes)\n" "$(stat -c%s $K/tt.exe 2>/dev/null)" \
    "$(stat -c%s /mnt/d/Downloads/tifftest_warpos.exe)"
fi
