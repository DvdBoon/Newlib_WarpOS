#!/bin/sh
export PATH=/gg/bin:$PATH
LD=/home/dennis/bu-ppc-install/bin/ppc-warpos-ld
V=/mnt/d/tmp/wosstart
L=/gg/ppc-warpos/lib
NL=/gg/ppc-warpos/newlib/lib
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rl-build
B=/mnt/d/tmp/libgloss-ll-build
R=/mnt/d/tmp/Newlib_WarpOS-git/libgloss
K=/mnt/d/tmp/nsfix
P=$K/patchlib
G=/mnt/d/tmp/gcctest
D=/mnt/d/Downloads
rm -rf $K; mkdir -p $K $P
cd $B || exit 1
INC="-I. -I$S/libgloss -I$NB/targ-include -I$S/newlib/libc/include"

echo "##### 1. compile nanosleep.c #####"
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable $INC -c $R/nanosleep.c -o $K/nanosleep.o \
  > $K/n.log 2>&1
rc=$?
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -Wall -Wextra $INC -c $R/nanosleep.c \
  -o $K/n.warn.o > $K/n.warn.log 2>&1
printf "  exit %s  %s b  errors %s  warnings %s  HA=%s LO=%s\n" "$rc" \
  "$([ -f $K/nanosleep.o ] && stat -c%s $K/nanosleep.o || echo NONE)" \
  "$(grep -c 'error:' $K/n.log)" "$(grep -c 'warning:' $K/n.warn.log)" \
  "$(ppc-morphos-readelf -r $K/nanosleep.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $K/nanosleep.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
grep -E 'error:|warning:' $K/n.warn.log | head -8 | sed 's/^/      /'
[ -f $K/nanosleep.o ] || exit 1

echo
echo "##### 2. does the OLD one warn about the uninitialised read? #####"
( cd /mnt/d/tmp/Newlib_WarpOS-git && git show HEAD:libgloss/nanosleep.c ) > $K/old_ns.c
ppc-morphos-gcc --specs=warpup -O2 -Wall -Wextra -Wuninitialized $INC -c $K/old_ns.c \
  -o $K/old_ns.o > $K/old.log 2>&1
printf "  old: exit %s  warnings %s\n" "$?" "$(grep -c 'warning:' $K/old.log)"
grep -E 'warning:' $K/old.log | head -6 | sed 's/^/      /'
printf "  new: warnings %s\n" "$(grep -c 'warning:' $K/n.warn.log)"

echo
echo "##### 3. patched archive #####"
cp $NL/libglosswos.a $K/patched.a
( cd $K && ppc-morphos-ar r patched.a nanosleep.o ) 2>&1 | sed 's|^|    |'
ppc-morphos-ranlib $K/patched.a
cp $K/patched.a $P/libglosswos.a
ppc-morphos-strip --strip-debug $P/libglosswos.a 2>/dev/null
ppc-morphos-ranlib $P/libglosswos.a
printf "  installed %s b / %s -> patched %s b / %s members\n" \
  "$(stat -c%s $NL/libglosswos.a)" "$(ppc-morphos-ar t $NL/libglosswos.a | wc -l)" \
  "$(stat -c%s $P/libglosswos.a)" "$(ppc-morphos-ar t $P/libglosswos.a | wc -l)"
rm -rf $K/a_i $K/a_n; mkdir -p $K/a_i $K/a_n
( cd $K/a_i && ppc-morphos-ar x $NL/libglosswos.a )
( cd $K/a_n && ppc-morphos-ar x $P/libglosswos.a )
d=0
for f in $K/a_i/*.o; do
  m=$(basename $f); cmp -s "$f" "$K/a_n/$m" || { d=$((d+1)); echo "    differs: $m"; }
done
printf "  differing: %s of %s   HA=%s LO=%s\n" "$d" "$(ls -1 $K/a_i/*.o | wc -l)" \
  "$(ppc-morphos-objdump -r $P/libglosswos.a 2>/dev/null | grep -c ADDR16_HA)" \
  "$(ppc-morphos-objdump -r $P/libglosswos.a 2>/dev/null | grep -c ADDR16_LO)"
ppc-morphos-nm $NL/libglosswos.a 2>/dev/null | awk '$2=="T"||$2=="D"||$2=="B"{print $3}' | sort -u > $K/s_i
ppc-morphos-nm $P/libglosswos.a  2>/dev/null | awk '$2=="T"||$2=="D"||$2=="B"{print $3}' | sort -u > $K/s_n
printf "  globals %s -> %s, lost: %s\n" "$(wc -l < $K/s_i)" "$(wc -l < $K/s_n)" \
  "$(comm -23 $K/s_i $K/s_n | tr '\n' ' ')"

echo
echo "##### 4. probe #####"
ppc-morphos-gcc --specs=warpup -O2 -Wall $INC -c $G/nstest.c -o $K/nstest.o \
  > $K/t.log 2>&1
printf "  compile exit %s  errors %s  warnings %s\n" "$?" \
  "$(grep -c 'error:' $K/t.log)" "$(grep -c 'warning:' $K/t.log)"
grep -E 'error:|warning:' $K/t.log | head -6 | sed 's/^/      /'
[ -f $K/nstest.o ] || exit 1
for pair in "nstest.exe -L$P" "ns_inst.exe"; do
  set -- $pair; out=$K/$1; shift
  $LD -s -o "$out" $V/wosstart68k.o $L/startupwos.o $K/nstest.o \
     "$@" -L$NL -L$L -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
     -y nanosleep > "$out.out" 2> "$out.err"
  printf "  %-14s ld exit %s  %7s b  undefined %s  elf2exe %s\n" \
    "$(basename $out)" "$?" "$(stat -c%s "$out" 2>/dev/null || echo NONE)" \
    "$(grep -c 'undefined reference' "$out.err")" \
    "$(cat "$out.out" "$out.err" | grep -ci elf2exe)"
  cat "$out.out" "$out.err" | grep -E "definition of _?nanosleep$" \
    | sed "s#$LD: ##" | sed 's/^/        /'
done
cmp -s $K/nstest.exe $K/ns_inst.exe \
  && echo "  IDENTICAL -- patched archive unused, do not deliver" \
  || echo "  DIFFER -- the new nanosleep.o is in nstest.exe"
cp $K/nstest.exe $D/nstest.exe
printf "  delivered %s b, matches: %s\n" "$(stat -c%s $D/nstest.exe)" \
  "$(cmp -s $D/nstest.exe $K/nstest.exe && echo yes || echo NO)"
printf "  /gg untouched: %s b\n" "$(stat -c%s $NL/libglosswos.a)"
echo DONE
