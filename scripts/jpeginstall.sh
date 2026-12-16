#!/bin/sh
export PATH=/gg/bin:$PATH
B=/mnt/d/tmp/wos-libs/jpeg/v10/jpeg-10
G=/mnt/d/tmp/gcctest
V=/mnt/d/tmp/wosstart
L=/gg/ppc-warpos/lib
NL=/gg/ppc-warpos/newlib/lib
INC=/gg/ppc-warpos/include
K=/mnt/d/tmp/wos-libs/jpeg/keep
LD=/home/dennis/bu-ppc-install/bin/ppc-amigaos-ld
rm -rf $K/u $K/s; mkdir -p $K/u $K/s

echo "##### 1. which headers are installed now, and do they need replacing? #####"
for h in jpeglib.h jconfig.h jmorecfg.h jerror.h; do
  i=$INC/$h; n=$B/$h
  if [ ! -f "$n" ]; then printf "  %-12s not in the source tree\n" "$h"; continue; fi
  if [ ! -f "$i" ]; then printf "  %-12s not installed; would be new (%s bytes)\n" "$h" "$(stat -c%s $n)"; continue; fi
  if cmp -s "$i" "$n"; then
    printf "  %-12s identical (%s bytes) - no-op\n" "$h" "$(stat -c%s $i)"
  else
    printf "  %-12s installed %s -> new %s bytes\n" "$h" "$(stat -c%s $i)" "$(stat -c%s $n)"
  fi
done

echo
echo "##### 2. strip --strip-debug #####"
ppc-morphos-nm $B/libjpeg.a 2>/dev/null | awk '$2=="T"||$2=="D"||$2=="B"||$2=="R"{print $2" "$3}' | sort -u > $K/pre.glob
cp $B/libjpeg.a $K/S.a
ppc-morphos-strip --strip-debug $K/S.a 2>$K/strip.err
ppc-morphos-ranlib $K/S.a 2>>$K/strip.err
ppc-morphos-nm $K/S.a 2>/dev/null | awk '$2=="T"||$2=="D"||$2=="B"||$2=="R"{print $2" "$3}' | sort -u > $K/post.glob
printf "  %s -> %s bytes   globals %s -> %s   lost %s\n" \
  "$(stat -c%s $B/libjpeg.a)" "$(stat -c%s $K/S.a)" \
  "$(wc -l < $K/pre.glob)" "$(wc -l < $K/post.glob)" \
  "$(comm -23 $K/pre.glob $K/post.glob | wc -l)"
comm -23 $K/pre.glob $K/post.glob | head -5 | sed 's/^/    /'
[ -s $K/strip.err ] && head -3 $K/strip.err | sed 's/^/    /'

echo
echo "##### 3. strip proof: every member, every code/data section #####"
( cd $K/u && ppc-morphos-ar x $B/libjpeg.a )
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
    cmp -s "$K/a.bin" "$K/b.bin" || { printf "    MISMATCH %-14s %s\n" "$m" "$sec"; bad=$((bad+1)); }
  done
done
printf "  %s sections across %s members; mismatches: %s\n" "$secs" "$mems" "$bad"
[ "$bad" != "0" ] && { echo "  stripping altered content - NOT installing"; exit 1; }
echo "  => stripping changed no code and no data in any member"

echo
echo "##### 4. install, with backups #####"
[ -f $NL/libjpeg.a.pre-fix ] || cp $NL/libjpeg.a $NL/libjpeg.a.pre-fix
for h in jpeglib.h jconfig.h jmorecfg.h jerror.h; do
  [ -f $B/$h ] || continue
  [ -f $INC/$h ] && { [ -f $INC/$h.pre-fix ] || cp $INC/$h $INC/$h.pre-fix; }
  cp $B/$h $INC/$h
done
cp $K/S.a $NL/libjpeg.a
ls -l $NL/libjpeg.a* $INC/jpeglib.h* $INC/jconfig.h* $INC/jmorecfg.h* $INC/jerror.h* 2>/dev/null \
  | awk '{printf "    %-48s %8s\n",$NF,$5}'
printf "  installed HA=%s LO=%s  debug bytes=%s  T=%s\n" \
  "$(ppc-morphos-readelf -r $NL/libjpeg.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $NL/libjpeg.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)" \
  "$(ppc-morphos-objdump -h $NL/libjpeg.a 2>/dev/null | awk '$2 ~ /^\.(stab|stabstr|debug)/ { s += strtonum("0x" $3) } END { print s+0 }')" \
  "$(ppc-morphos-nm $NL/libjpeg.a 2>/dev/null | awk '$2=="T"' | wc -l)"
printf "  installed header: %s\n" "$(grep -hE '#define JPEG_LIB_VERSION ' $INC/jpeglib.h | head -1 | tr -s ' ')"

echo
echo "##### 5. the consumers: symbols resolve, but the version check will not #####"
ppc-morphos-nm $NL/libjpeg.a 2>/dev/null | awk '$2=="T"{print $3}' | sort -u > $K/inst.sym
for lib in libSDL_image libtiff; do
  a=$NL/$lib.a
  [ -f "$a" ] || continue
  miss=0; n=0
  for s in $(ppc-morphos-nm "$a" 2>/dev/null | awk '$1=="U" && $2 ~ /^jpeg_/{print $2}' | sort -u); do
    n=$((n+1)); grep -qx "$s" $K/inst.sym || miss=$((miss+1))
  done
  printf "  %-16s %s jpeg symbols, %s unresolved at link time\n" "$lib" "$n" "$miss"
done
printf "  but both were compiled against JPEG_LIB_VERSION 90 with a 488-byte struct,\n"
printf "  and the installed library is 100 with 496, so a NEW link using them would\n"
printf "  fail at run time until each is rebuilt.\n"

echo
echo "##### 6. relink the test from the INSTALLED header and archive #####"
ppc-morphos-gcc --specs=warpup -O2 -I$G -c $G/jpegtest.c -o $K/jt.o 2>$K/jt.clog
printf "  compile exit %s  errors %s  warnings %s\n" "$?" \
  "$(grep -c 'error:' $K/jt.clog)" "$(grep -c 'warning:' $K/jt.clog)"
grep -E "error:|warning:" $K/jt.clog | head -5 | sed 's/^/    /'
echo "  --- which headers, with only -I for the vector? ---"
ppc-morphos-gcc --specs=warpup -O2 -I$G -E $G/jpegtest.c 2>/dev/null \
  | grep -oE '"[^"]*(jpeglib|jconfig|jmorecfg)\.h"' | sort -u | sed 's/^/    /'
$LD -s -o $K/jt.exe $V/wosstart68k.o $L/startupwos.o $K/jt.o \
   -L$NL -L$L -ljpeg -lz -lm -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
   > $K/jt.lout 2> $K/jt.ltrace
printf "  ld exit %s  size %s  undefined %s\n" "$?" \
  "$(stat -c%s $K/jt.exe 2>/dev/null)" "$(grep -c 'undefined reference' $K/jt.ltrace)"
if cmp -s $K/jt.exe /mnt/d/Downloads/jpegtest_warpos.exe; then
  echo "  byte-identical to the binary that scored 1023"
else
  printf "  DIFFERS (%s / %s bytes) - needs a re-run\n" \
    "$(stat -c%s $K/jt.exe 2>/dev/null)" \
    "$(stat -c%s /mnt/d/Downloads/jpegtest_warpos.exe)"
fi
