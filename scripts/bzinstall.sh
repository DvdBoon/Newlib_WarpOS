#!/bin/sh
export PATH=/gg/bin:$PATH
B=/mnt/d/tmp/wos-libs/bzip2/bzip2-1.0.8
G=/mnt/d/tmp/gcctest
V=/mnt/d/tmp/wosstart
L=/gg/ppc-warpos/lib
NL=/gg/ppc-warpos/newlib/lib
INC=/gg/ppc-warpos/include
K=/mnt/d/tmp/wos-libs/bzip2/keep
LD=/home/dennis/bu-ppc-install/bin/ppc-amigaos-ld
rm -rf $K && mkdir -p $K

echo "##### 1. does the new bzlib.h differ from the installed one? #####"
printf "  installed: %s bytes   new: %s bytes\n" \
  "$(stat -c%s $INC/bzlib.h)" "$(stat -c%s $B/bzlib.h)"
if cmp -s $INC/bzlib.h $B/bzlib.h; then
  echo "  identical - replacing it is a no-op"
else
  echo "  they differ:"
  diff $INC/bzlib.h $B/bzlib.h | head -20 | sed 's/^/    /'
fi

echo
echo "##### 2. strip --strip-debug #####"
ppc-morphos-nm $B/libbz2.a 2>/dev/null | awk '$2=="T"||$2=="D"||$2=="B"||$2=="R"{print $2" "$3}' | sort -u > $K/pre.glob
cp $B/libbz2.a $K/S.a
ppc-morphos-strip --strip-debug $K/S.a 2>$K/strip.err
ppc-morphos-ranlib $K/S.a 2>>$K/strip.err
ppc-morphos-nm $K/S.a 2>/dev/null | awk '$2=="T"||$2=="D"||$2=="B"||$2=="R"{print $2" "$3}' | sort -u > $K/post.glob
printf "  %s -> %s bytes   globals %s -> %s   lost %s\n" \
  "$(stat -c%s $B/libbz2.a)" "$(stat -c%s $K/S.a)" \
  "$(wc -l < $K/pre.glob)" "$(wc -l < $K/post.glob)" \
  "$(comm -23 $K/pre.glob $K/post.glob | wc -l)"
comm -23 $K/pre.glob $K/post.glob | head -5 | sed 's/^/    /'
[ -s $K/strip.err ] && head -3 $K/strip.err | sed 's/^/    /'

echo
echo "##### 2b. EVERY member, EVERY code/data section: unstripped vs stripped #####"
mkdir -p $K/u $K/s
( cd $K/u && ppc-morphos-ar x $B/libbz2.a )
( cd $K/s && ppc-morphos-ar x $K/S.a )
bad=0; secs=0; mems=0
for f in $K/u/*.o; do
  m=$(basename $f); mems=$((mems+1))
  # every PROGBITS section this member has
  for sec in $(ppc-morphos-objdump -h "$f" 2>/dev/null | awk '$2 ~ /^\./ {print $2}' | sort -u); do
    case "$sec" in .stab|.stabstr|.debug*) continue ;; esac
    ppc-morphos-objcopy -O binary --only-section="$sec" "$f"      "$K/u.bin" 2>/dev/null
    ppc-morphos-objcopy -O binary --only-section="$sec" "$K/s/$m" "$K/s.bin" 2>/dev/null
    secs=$((secs+1))
    if ! cmp -s "$K/u.bin" "$K/s.bin"; then
      printf "    MISMATCH %-16s %s\n" "$m" "$sec"
      bad=$((bad+1))
    fi
  done
done
printf "  compared %s sections across %s members; mismatches: %s\n" "$secs" "$mems" "$bad"
[ "$bad" = "0" ] && echo "  => stripping changed no code and no data in ANY member, linked or not"
[ "$bad" != "0" ] && { echo "  => stripping altered content - NOT installing"; exit 1; }

echo
echo "##### 3. install, with backups #####"
[ -f $NL/libbz2.a.pre-fix ] || cp $NL/libbz2.a $NL/libbz2.a.pre-fix
[ -f $INC/bzlib.h.pre-fix ] || cp $INC/bzlib.h $INC/bzlib.h.pre-fix
cp $K/S.a     $NL/libbz2.a
cp $B/bzlib.h $INC/bzlib.h
ls -l $NL/libbz2.a* $INC/bzlib.h* 2>/dev/null | awk '{printf "    %-48s %8s\n",$NF,$5}'
printf "  installed HA=%s LO=%s   debug bytes=%s   exported T=%s\n" \
  "$(ppc-morphos-readelf -r $NL/libbz2.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $NL/libbz2.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)" \
  "$(ppc-morphos-objdump -h $NL/libbz2.a 2>/dev/null | awk '$2 ~ /^\.(stab|stabstr|debug)/ { s += strtonum("0x" $3) } END { print s+0 }')" \
  "$(ppc-morphos-nm $NL/libbz2.a 2>/dev/null | awk '$2=="T"' | wc -l)"

echo
echo "##### 4. rebuild the test from the INSTALLED header and archives only #####"
ppc-morphos-gcc --specs=warpup -O2 -I$G -c $G/bztest.c -o $K/bz.o 2>$K/bz.log
printf "  compile exit: %s   errors: %s   warnings: %s\n" "$?" \
  "$(grep -c 'error:' $K/bz.log)" "$(grep -c 'warning:' $K/bz.log)"
grep -E "error:|warning:" $K/bz.log | head -5 | sed 's/^/    /'
echo "  --- which headers, with only -I for the vector? ---"
ppc-morphos-gcc --specs=warpup -O2 -I$G -E $G/bztest.c 2>/dev/null \
  | grep -oE '"[^"]*(bzlib|zlib)\.h"' | sort -u | sed 's/^/    /'
$LD -s -o $K/bz.exe $V/wosstart68k.o $L/startupwos.o $K/bz.o \
   -L$NL -L$L -lbz2 -lz -lgccwos -lm -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
   > $K/bz.out 2> $K/bz.trace
printf "  ld exit: %s   size: %s   undefined: %s\n" "$?" \
  "$(stat -c%s $K/bz.exe 2>/dev/null)" \
  "$(grep -c 'undefined reference' $K/bz.trace)"
grep 'undefined reference' $K/bz.trace | head -5 | sed 's/^/    /'
if cmp -s $K/bz.exe /mnt/d/Downloads/bztest_warpos.exe; then
  echo "  byte-identical to the binary that scored 1023"
else
  printf "  DIFFERS (%s / %s bytes), differing bytes: %s - needs a re-run\n" \
    "$(stat -c%s $K/bz.exe 2>/dev/null)" \
    "$(stat -c%s /mnt/d/Downloads/bztest_warpos.exe)" \
    "$(cmp -l $K/bz.exe /mnt/d/Downloads/bztest_warpos.exe 2>/dev/null | wc -l)"
  cp $K/bz.exe /mnt/d/Downloads/bztest_installed.exe
  echo "  delivered as bztest_installed.exe for a confirming run"
fi
