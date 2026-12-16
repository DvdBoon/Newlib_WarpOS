#!/bin/sh
export PATH=/gg/bin:$PATH
D=/mnt/d/tmp/wos-libs/libmad
M=$D/libmad-0.15.1b
G=/mnt/d/tmp/gcctest
V=/mnt/d/tmp/wosstart
L=/gg/ppc-warpos/lib
NL=/gg/ppc-warpos/newlib/lib
INC=/gg/ppc-warpos/include
K=$D/keep
LD=/home/dennis/bu-ppc-install/bin/ppc-amigaos-ld
rm -rf $K/u $K/s; mkdir -p $K/u $K/s

echo "##### 1. how does the new mad.h differ from the installed one? #####"
printf "  installed %s bytes, new %s bytes\n" \
  "$(stat -c%s $INC/mad.h)" "$(stat -c%s $M/mad.h)"
diff $INC/mad.h $M/mad.h > $K/hdr.diff 2>&1
printf "  diff lines: %s\n" "$(wc -l < $K/hdr.diff)"
head -24 $K/hdr.diff | sed 's/^/    /'

echo
echo "##### 2. strip #####"
ppc-morphos-nm $M/libmad.a 2>/dev/null | awk '$2=="T"||$2=="D"||$2=="B"||$2=="R"{print $2" "$3}' | sort -u > $K/pre.glob
cp $M/libmad.a $K/S.a
ppc-morphos-strip --strip-debug $K/S.a 2>$K/strip.err
ppc-morphos-ranlib $K/S.a 2>>$K/strip.err
ppc-morphos-nm $K/S.a 2>/dev/null | awk '$2=="T"||$2=="D"||$2=="B"||$2=="R"{print $2" "$3}' | sort -u > $K/post.glob
printf "  %s -> %s bytes   globals %s -> %s   lost %s\n" \
  "$(stat -c%s $M/libmad.a)" "$(stat -c%s $K/S.a)" \
  "$(wc -l < $K/pre.glob)" "$(wc -l < $K/post.glob)" \
  "$(comm -23 $K/pre.glob $K/post.glob | wc -l)"

echo
echo "##### 3. strip proof #####"
( cd $K/u && ppc-morphos-ar x $M/libmad.a )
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
[ -f $NL/libmad.a.pre-fix ] || cp $NL/libmad.a $NL/libmad.a.pre-fix
[ -f $INC/mad.h.pre-fix ]   || cp $INC/mad.h   $INC/mad.h.pre-fix
cp $K/S.a   $NL/libmad.a
cp $M/mad.h $INC/mad.h
ls -l $NL/libmad.a* $INC/mad.h* 2>/dev/null | awk '{printf "    %-44s %8s\n",$NF,$5}'
printf "  HA=%s LO=%s  debug=%s  T=%s\n" \
  "$(ppc-morphos-readelf -r $NL/libmad.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $NL/libmad.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)" \
  "$(ppc-morphos-objdump -h $NL/libmad.a 2>/dev/null | awk '$2 ~ /^\.(stab|stabstr|debug)/ { s += strtonum("0x" $3) } END { print s+0 }')" \
  "$(ppc-morphos-nm $NL/libmad.a 2>/dev/null | awk '$2=="T"' | wc -l)"
printf "  installed mad.h declares: %s\n" \
  "$(grep -E '^# define (FPM_|OPT_)' $INC/mad.h | tr '\n' ' ')"

echo
echo "##### 5. libSDL_mixer: every mad_* symbol it needs #####"
ppc-morphos-nm $NL/libmad.a 2>/dev/null | awk 'NF==3 && $2!="U"{print $3}' | sort -u > $K/inst.all
miss=0; n=0
for s in $(ppc-morphos-nm $NL/libSDL_mixer.a 2>/dev/null | awk '$1=="U" && $2 ~ /^mad_/{print $2}' | sort -u); do
  n=$((n+1))
  if ! grep -qx "$s" $K/inst.all; then
    own=$(ppc-morphos-nm $NL/libSDL_mixer.a 2>/dev/null | awk -v s="$s" '$NF==s && $(NF-1)!="U"{print $(NF-1)}' | head -1)
    if [ -n "$own" ]; then
      printf "    %-18s defined by libSDL_mixer itself (%s)\n" "$s" "$own"
    else
      printf "    %-18s NOT FOUND ANYWHERE\n" "$s"; miss=$((miss+1))
    fi
  fi
done
printf "  %s mad_* references, unresolvable: %s\n" "$n" "$miss"

echo
echo "##### 6. relink the test from the INSTALLED header and archive #####"
ppc-morphos-gcc --specs=warpup -O2 -I$G -c $G/madtest.c -o $K/mt.o 2>$K/mt.clog
printf "  compile exit %s  errors %s  warnings %s\n" "$?" \
  "$(grep -c 'error:' $K/mt.clog)" "$(grep -c 'warning:' $K/mt.clog)"
grep "error:" $K/mt.clog | head -3 | sed 's/^/    /'
printf "  which mad.h? %s\n" \
  "$(ppc-morphos-gcc --specs=warpup -O2 -I$G -E $G/madtest.c 2>/dev/null | grep -oE '\"[^\"]*mad\.h\"' | sort -u | tr '\n' ' ')"
$LD -s -o $K/mt.exe $V/wosstart68k.o $L/startupwos.o $K/mt.o \
   -L$NL -L$L -lmad -lm -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
   > /dev/null 2> $K/mt.ltrace
printf "  ld exit %s  size %s  undefined %s\n" "$?" \
  "$(stat -c%s $K/mt.exe 2>/dev/null)" "$(grep -c 'undefined reference' $K/mt.ltrace)"
if cmp -s $K/mt.exe /mnt/d/Downloads/madtest_warpos.exe; then
  echo "  byte-identical to the binary that scored 1023"
else
  printf "  DIFFERS (%s / %s bytes)\n" "$(stat -c%s $K/mt.exe 2>/dev/null)" \
    "$(stat -c%s /mnt/d/Downloads/madtest_warpos.exe)"
fi
