#!/bin/sh
export PATH=/gg/bin:$PATH
P=/mnt/d/tmp/wos-libs/libpng/sf_gz/libpng-1.6.59
G=/mnt/d/tmp/gcctest
V=/mnt/d/tmp/wosstart
L=/gg/ppc-warpos/lib
NL=/gg/ppc-warpos/newlib/lib
INC=/gg/ppc-warpos/include
K=/mnt/d/tmp/wos-libs/libpng/keep
LD=/home/dennis/bu-ppc-install/bin/ppc-amigaos-ld
rm -rf $K/u $K/s; mkdir -p $K/u $K/s

echo "##### 1. strip --strip-debug #####"
ppc-morphos-nm $P/libpng.a 2>/dev/null | awk '$2=="T"||$2=="D"||$2=="B"||$2=="R"{print $2" "$3}' | sort -u > $K/pre.glob
cp $P/libpng.a $K/S.a
ppc-morphos-strip --strip-debug $K/S.a 2>$K/strip.err
ppc-morphos-ranlib $K/S.a 2>>$K/strip.err
ppc-morphos-nm $K/S.a 2>/dev/null | awk '$2=="T"||$2=="D"||$2=="B"||$2=="R"{print $2" "$3}' | sort -u > $K/post.glob
printf "  %s -> %s bytes   globals %s -> %s   lost %s\n" \
  "$(stat -c%s $P/libpng.a)" "$(stat -c%s $K/S.a)" \
  "$(wc -l < $K/pre.glob)" "$(wc -l < $K/post.glob)" \
  "$(comm -23 $K/pre.glob $K/post.glob | wc -l)"
comm -23 $K/pre.glob $K/post.glob | head -5 | sed 's/^/    /'
[ -s $K/strip.err ] && head -3 $K/strip.err | sed 's/^/    /'

echo
echo "##### 2. strip proof: every member, every code/data section #####"
( cd $K/u && ppc-morphos-ar x $P/libpng.a )
( cd $K/s && ppc-morphos-ar x $K/S.a )
bad=0; secs=0; mems=0
for f in $K/u/*.o; do
  m=$(basename $f); mems=$((mems+1))
  [ -f "$K/s/$m" ] || { printf "    MISSING in stripped: %s\n" "$m"; bad=$((bad+1)); continue; }
  for sec in $(ppc-morphos-objdump -h "$f" 2>/dev/null | awk '$2 ~ /^\./ {print $2}' | sort -u); do
    case "$sec" in .stab|.stabstr|.debug*) continue ;; esac
    ppc-morphos-objcopy -O binary --only-section="$sec" "$f"      "$K/a.bin" 2>/dev/null
    ppc-morphos-objcopy -O binary --only-section="$sec" "$K/s/$m" "$K/b.bin" 2>/dev/null
    secs=$((secs+1))
    cmp -s "$K/a.bin" "$K/b.bin" || { printf "    MISMATCH %-16s %s\n" "$m" "$sec"; bad=$((bad+1)); }
  done
done
printf "  %s sections across %s members; mismatches: %s\n" "$secs" "$mems" "$bad"
[ "$bad" != "0" ] && { echo "  stripping altered content - NOT installing"; exit 1; }
echo "  => stripping changed no code and no data in any member"

echo
echo "##### 3. what is /gg/bin/libpng-config, and is it stale? #####"
grep -nE "^version=|^VERSION|libpng16|prefix=" /gg/bin/libpng-config 2>/dev/null | head -8 | sed 's/^/  /'

echo
echo "##### 4. install, with backups #####"
[ -f $NL/libpng.a.pre-fix ]     || cp $NL/libpng.a     $NL/libpng.a.pre-fix
[ -f $INC/png.h.pre-fix ]       || cp $INC/png.h       $INC/png.h.pre-fix
[ -f $INC/pngconf.h.pre-fix ]   || cp $INC/pngconf.h   $INC/pngconf.h.pre-fix
[ -f $INC/pnglibconf.h.pre-fix ]|| cp $INC/pnglibconf.h $INC/pnglibconf.h.pre-fix
cp $K/S.a          $NL/libpng.a
cp $P/png.h        $INC/png.h
cp $P/pngconf.h    $INC/pngconf.h
cp $P/pnglibconf.h $INC/pnglibconf.h
ls -l $NL/libpng.a* $INC/png.h* $INC/pngconf.h* $INC/pnglibconf.h* 2>/dev/null \
  | awk '{printf "    %-48s %8s\n",$NF,$5}'
printf "  installed HA=%s LO=%s  debug bytes=%s  T=%s\n" \
  "$(ppc-morphos-readelf -r $NL/libpng.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $NL/libpng.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)" \
  "$(ppc-morphos-objdump -h $NL/libpng.a 2>/dev/null | awk '$2 ~ /^\.(stab|stabstr|debug)/ { s += strtonum("0x" $3) } END { print s+0 }')" \
  "$(ppc-morphos-nm $NL/libpng.a 2>/dev/null | awk '$2=="T"' | wc -l)"
printf "  installed header: %s\n" "$(grep -h 'PNG_LIBPNG_VER_STRING' $INC/png.h | head -1)"
printf "  installed pnglibconf PNG_ZLIB_VERNUM: %s\n" "$(grep -h 'PNG_ZLIB_VERNUM' $INC/pnglibconf.h)"

echo
echo "##### 5. do SDL_image and freetype still resolve against the installed copy? #####"
ppc-morphos-nm $NL/libpng.a 2>/dev/null | awk '$2=="T"||$2=="D"||$2=="B"||$2=="R"{print $3}' | sort -u > $K/inst.all
for lib in libSDL_image libfreetype; do
  a=$NL/$lib.a
  [ -f "$a" ] || continue
  miss=0; n=0
  for s in $(ppc-morphos-nm "$a" 2>/dev/null | awk '$1=="U" && $2 ~ /^png_/{print $2}' | sort -u); do
    n=$((n+1)); grep -qx "$s" $K/inst.all || { printf "    %s MISSING %s\n" "$lib" "$s"; miss=$((miss+1)); }
  done
  printf "  %-16s needs %s png symbols, missing %s\n" "$lib" "$n" "$miss"
done

echo
echo "##### 6. relink both tests from the INSTALLED header and archive #####"
for t in pngmytest pngtest; do
  if [ "$t" = "pngmytest" ]; then
    ppc-morphos-gcc --specs=warpup -O2 -I$G -c $G/pngmytest.c -o $K/$t.o 2>$K/$t.clog
  else
    ppc-morphos-gcc --specs=warpup -O2 -c $P/pngtest.c -o $K/$t.o 2>$K/$t.clog
  fi
  printf "  %-10s compile exit %s  errors %s  warnings %s\n" "$t" "$?" \
    "$(grep -c 'error:' $K/$t.clog)" "$(grep -c 'warning:' $K/$t.clog)"
  grep -E "error:" $K/$t.clog | head -3 | sed 's/^/      /'
  $LD -s -o $K/$t.exe $V/wosstart68k.o $L/startupwos.o $K/$t.o \
     -L$NL -L$L -lpng -lz -lm -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
     > $K/$t.lout 2> $K/$t.ltrace
  printf "             ld exit %s  size %s  undefined %s\n" "$?" \
    "$(stat -c%s $K/$t.exe 2>/dev/null)" "$(grep -c 'undefined reference' $K/$t.ltrace)"
  grep 'undefined reference' $K/$t.ltrace | head -3 | sed 's/^/      /'
  if cmp -s $K/$t.exe /mnt/d/Downloads/${t}_warpos.exe; then
    echo "             byte-identical to the binary you ran"
  else
    printf "             DIFFERS (%s / %s bytes) - needs a re-run\n" \
      "$(stat -c%s $K/$t.exe 2>/dev/null)" \
      "$(stat -c%s /mnt/d/Downloads/${t}_warpos.exe 2>/dev/null)"
  fi
done
