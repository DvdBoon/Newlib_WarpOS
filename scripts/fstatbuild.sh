#!/bin/sh
# Finding 13: fstat() on a socket. Build fstat.c plus sockstat.c, which is in the
# repo but in no archive member, and add both to a patched archive.
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rl-build
B=/mnt/d/tmp/libgloss-ll-build
R=/mnt/d/tmp/Newlib_WarpOS-git/libgloss
NL=/gg/ppc-warpos/newlib/lib
K=/mnt/d/tmp/fstatfix
P=$K/patchlib
rm -rf $K; mkdir -p $K $P

cd $B || { echo "no build dir $B"; exit 1; }
INC="-I. -I$S/libgloss -I$NB/targ-include -I$S/newlib/libc/include"
NEW="fstat sockstat"

echo "##### 1. compile, warnings on #####"
for b in $NEW; do
  ppc-morphos-gcc --specs=warpup -O2 -mrelocatable $INC -c "$R/$b.c" -o "$K/$b.o" \
    > "$K/$b.log" 2>&1
  rc=$?
  ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -Wall -Wextra $INC -c "$R/$b.c" \
    -o "$K/$b.warn.o" > "$K/$b.warn.log" 2>&1
  printf "  %-9s exit %s  %6s b  errors %s  warnings %s  HA=%s LO=%s\n" \
    "$b" "$rc" "$([ -f $K/$b.o ] && stat -c%s $K/$b.o || echo NONE)" \
    "$(grep -c 'error:' $K/$b.log)" "$(grep -c 'warning:' $K/$b.warn.log)" \
    "$(ppc-morphos-readelf -r $K/$b.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
    "$(ppc-morphos-readelf -r $K/$b.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
  grep -E 'error:|warning:' "$K/$b.warn.log" | head -6 | sed 's/^/      /'
done
for b in $NEW; do [ -f $K/$b.o ] || { echo "  missing object, stopping"; exit 1; }; done

echo
echo "##### 2. what fstat.o needs now, and who provides it #####"
ppc-morphos-nm --undefined-only $K/fstat.o | awk '{print "      "$NF}' | sort
echo "  sockstat.o defines:"
ppc-morphos-nm --defined-only $K/sockstat.o | sed 's/^/      /'

echo
echo "##### 3. patched archive: fstat.o replaced, sockstat.o ADDED #####"
cp $NL/libglosswos.a $K/patched.a
( cd $K && ppc-morphos-ar r patched.a fstat.o sockstat.o ) 2>&1 | sed 's|^|    |'
ppc-morphos-ranlib $K/patched.a
cp $K/patched.a $P/libglosswos.a
ppc-morphos-strip --strip-debug $P/libglosswos.a 2> $K/strip.err
ppc-morphos-ranlib $P/libglosswos.a
printf "  installed %s b / %s members  ->  patched %s b / %s members\n" \
  "$(stat -c%s $NL/libglosswos.a)" "$(ppc-morphos-ar t $NL/libglosswos.a | wc -l)" \
  "$(stat -c%s $P/libglosswos.a)" "$(ppc-morphos-ar t $P/libglosswos.a | wc -l)"
[ -s $K/strip.err ] && sed 's/^/    strip: /' $K/strip.err
printf "  patched HA=%s LO=%s\n" \
  "$(ppc-morphos-objdump -r $P/libglosswos.a 2>/dev/null | grep -c ADDR16_HA)" \
  "$(ppc-morphos-objdump -r $P/libglosswos.a 2>/dev/null | grep -c ADDR16_LO)"
printf "  __sockstat now defined in the archive: %s\n" \
  "$(ppc-morphos-nm --defined-only $P/libglosswos.a 2>/dev/null | grep -c ' T _*__sockstat$')"

echo
echo "##### 4. which members differ, and what was gained #####"
rm -rf $K/a_i $K/a_n; mkdir -p $K/a_i $K/a_n
( cd $K/a_i && ppc-morphos-ar x $NL/libglosswos.a )
( cd $K/a_n && ppc-morphos-ar x $P/libglosswos.a )
diffn=0
for f in $K/a_i/*.o; do
  m=$(basename $f)
  [ -f "$K/a_n/$m" ] || { echo "    MISSING $m"; diffn=$((diffn+1)); continue; }
  cmp -s "$f" "$K/a_n/$m" || { diffn=$((diffn+1)); echo "    differs: $m"; }
done
printf "  differing: %s of %s\n" "$diffn" "$(ls -1 $K/a_i/*.o | wc -l)"
echo "  members present only in the patched archive:"
for f in $K/a_n/*.o; do
  m=$(basename $f); [ -f "$K/a_i/$m" ] || echo "    added: $m"
done

echo
echo "##### 5. globals: nothing lost, __sockstat gained #####"
ppc-morphos-nm $NL/libglosswos.a 2>/dev/null | awk '$2=="T"||$2=="D"||$2=="B"{print $3}' | sort -u > $K/s_i
ppc-morphos-nm $P/libglosswos.a  2>/dev/null | awk '$2=="T"||$2=="D"||$2=="B"{print $3}' | sort -u > $K/s_n
printf "  installed %s   patched %s\n" "$(wc -l < $K/s_i)" "$(wc -l < $K/s_n)"
echo "  lost:";   comm -23 $K/s_i $K/s_n | sed 's/^/      /'
echo "  gained:"; comm -13 $K/s_i $K/s_n | sed 's/^/      /'
echo DONE
