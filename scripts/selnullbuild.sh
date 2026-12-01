#!/bin/sh
# Finding 26: select.c's NULL timeout. Build only, do not install.
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rl-build
B=/mnt/d/tmp/libgloss-ll-build
R=/mnt/d/tmp/Newlib_WarpOS-git/libgloss
NL=/gg/ppc-warpos/newlib/lib
K=/mnt/d/tmp/selnullfix
P=$K/patchlib
rm -rf $K; mkdir -p $K $P

cd $B || { echo "no build dir $B"; exit 1; }
INC="-I. -I$S/libgloss -I$NB/targ-include -I$S/newlib/libc/include"

echo "##### 1. compile, warnings on #####"
b=select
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
grep -E 'error:|warning:' "$K/$b.warn.log" | head -12 | sed 's/^/      /'
[ -f $K/$b.o ] || { echo "  no object, stopping"; exit 1; }

echo
echo "##### 2. the NULL guard is really in the instruction stream #####"
ppc-morphos-ar p $NL/libglosswos.a select.o > $K/old.o 2>/dev/null
printf "  old member %s b   new object %s b\n" \
  "$([ -s $K/old.o ] && stat -c%s $K/old.o || echo ABSENT)" "$(stat -c%s $K/select.o)"
echo "  imports, old vs new:"
ppc-morphos-nm --undefined-only $K/old.o 2>/dev/null | awk '{print $NF}' | sort > $K/u_o
ppc-morphos-nm --undefined-only $K/select.o | awk '{print $NF}' | sort > $K/u_n
diff $K/u_o $K/u_n > $K/u.diff 2>&1 && echo "      identical" || sed 's/^/      /' $K/u.diff
echo "  usleep still called (it must be, for tv_usec != 0):"
printf "      old %s   new %s\n" \
  "$(ppc-morphos-nm --undefined-only $K/old.o 2>/dev/null | grep -c usleep)" \
  "$(ppc-morphos-nm --undefined-only $K/select.o | grep -c usleep)"

echo
echo "##### 3. patched archive, NOT installed #####"
cp $NL/libglosswos.a $K/patched.a
( cd $K && ppc-morphos-ar r patched.a select.o ) 2>&1 | sed 's|^|    |'
ppc-morphos-ranlib $K/patched.a
cp $K/patched.a $P/libglosswos.a
ppc-morphos-strip --strip-debug $P/libglosswos.a 2> $K/strip.err
ppc-morphos-ranlib $P/libglosswos.a
printf "  installed %s b / %s members  ->  patched %s b / %s members\n" \
  "$(stat -c%s $NL/libglosswos.a)" "$(ppc-morphos-ar t $NL/libglosswos.a | wc -l)" \
  "$(stat -c%s $P/libglosswos.a)" "$(ppc-morphos-ar t $P/libglosswos.a | wc -l)"
[ -s $K/strip.err ] && sed 's/^/    strip: /' $K/strip.err
printf "  patched HA=%s LO=%s  debug %s\n" \
  "$(ppc-morphos-objdump -r $P/libglosswos.a 2>/dev/null | grep -c ADDR16_HA)" \
  "$(ppc-morphos-objdump -r $P/libglosswos.a 2>/dev/null | grep -c ADDR16_LO)" \
  "$(ppc-morphos-objdump -h $P/libglosswos.a 2>/dev/null | grep -cE '\.debug|\.stab')"

echo
echo "##### 4. exactly one member differs #####"
rm -rf $K/a_i $K/a_n; mkdir -p $K/a_i $K/a_n
( cd $K/a_i && ppc-morphos-ar x $NL/libglosswos.a )
( cd $K/a_n && ppc-morphos-ar x $P/libglosswos.a )
d=0
for f in $K/a_i/*.o; do
  m=$(basename $f)
  cmp -s "$f" "$K/a_n/$m" || { d=$((d+1)); echo "    differs: $m"; }
done
printf "  differing: %s of %s\n" "$d" "$(ls -1 $K/a_i/*.o | wc -l)"
ppc-morphos-nm $NL/libglosswos.a 2>/dev/null | awk '$2=="T"||$2=="D"||$2=="B"{print $3}' | sort -u > $K/s_i
ppc-morphos-nm $P/libglosswos.a  2>/dev/null | awk '$2=="T"||$2=="D"||$2=="B"{print $3}' | sort -u > $K/s_n
printf "  globals installed %s  patched %s\n" "$(wc -l < $K/s_i)" "$(wc -l < $K/s_n)"
echo "  lost:";   comm -23 $K/s_i $K/s_n | sed 's/^/      /'
echo "  gained:"; comm -13 $K/s_i $K/s_n | sed 's/^/      /'
echo DONE
