#!/bin/sh
export PATH=/gg/bin:$PATH
LD=/home/dennis/bu-ppc-install/bin/ppc-warpos-ld
V=/mnt/d/tmp/wosstart
L=/gg/ppc-warpos/lib
NL=/gg/ppc-warpos/newlib/lib
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rl-build
B=/mnt/d/tmp/libgloss-ll-build
K=/mnt/d/tmp/sleepfix
P=$K/patchlib
G=/mnt/d/tmp/gcctest
D=/mnt/d/Downloads
cd $B || exit 1
INC="-I. -I$S/libgloss -I$NB/targ-include -I$S/newlib/libc/include"

echo "##### 1. patched archive #####"
cp $NL/libglosswos.a $K/patched.a
( cd $K && ppc-morphos-ar r patched.a sleep.o ) 2>&1 | sed 's|^|    |'
ppc-morphos-ranlib $K/patched.a
cp $K/patched.a $P/libglosswos.a
ppc-morphos-strip --strip-debug $P/libglosswos.a 2>/dev/null
ppc-morphos-ranlib $P/libglosswos.a
printf "  installed %s b / %s -> patched %s b / %s members\n" \
  "$(stat -c%s $NL/libglosswos.a)" "$(ppc-morphos-ar t $NL/libglosswos.a | wc -l)" \
  "$(stat -c%s $P/libglosswos.a)" "$(ppc-morphos-ar t $P/libglosswos.a | wc -l)"
printf "  HA=%s LO=%s\n" \
  "$(ppc-morphos-objdump -r $P/libglosswos.a 2>/dev/null | grep -c ADDR16_HA)" \
  "$(ppc-morphos-objdump -r $P/libglosswos.a 2>/dev/null | grep -c ADDR16_LO)"
rm -rf $K/a_i $K/a_n; mkdir -p $K/a_i $K/a_n
( cd $K/a_i && ppc-morphos-ar x $NL/libglosswos.a )
( cd $K/a_n && ppc-morphos-ar x $P/libglosswos.a )
d=0
for f in $K/a_i/*.o; do
  m=$(basename $f); cmp -s "$f" "$K/a_n/$m" || { d=$((d+1)); echo "    differs: $m"; }
done
printf "  differing: %s of %s\n" "$d" "$(ls -1 $K/a_i/*.o | wc -l)"
ppc-morphos-nm $NL/libglosswos.a 2>/dev/null | awk '$2=="T"||$2=="D"||$2=="B"{print $3}' | sort -u > $K/s_i
ppc-morphos-nm $P/libglosswos.a  2>/dev/null | awk '$2=="T"||$2=="D"||$2=="B"{print $3}' | sort -u > $K/s_n
printf "  globals %s -> %s, lost: %s\n" "$(wc -l < $K/s_i)" "$(wc -l < $K/s_n)" \
  "$(comm -23 $K/s_i $K/s_n | tr '\n' ' ')"

echo
echo "##### 2. compile and link the probe #####"
ppc-morphos-gcc --specs=warpup -O2 -Wall $INC -c $G/sleeptest.c -o $K/sleeptest.o \
  > $K/st.log 2>&1
printf "  compile exit %s  errors %s  warnings %s\n" "$?" \
  "$(grep -c 'error:' $K/st.log)" "$(grep -c 'warning:' $K/st.log)"
grep -E 'error:|warning:' $K/st.log | head -6 | sed 's/^/      /'
[ -f $K/sleeptest.o ] || exit 1

link() {
  out=$1; shift
  $LD -s -o "$out" $V/wosstart68k.o $L/startupwos.o $K/sleeptest.o \
     "$@" -L$NL -L$L -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
     -y sleep > "$out.out" 2> "$out.err"
  printf "  %-20s ld exit %s  %7s b  undefined %s  elf2exe %s\n" \
    "$(basename $out)" "$?" "$(stat -c%s "$out" 2>/dev/null || echo NONE)" \
    "$(grep -c 'undefined reference' "$out.err")" \
    "$(cat "$out.out" "$out.err" | grep -ci elf2exe)"
  cat "$out.out" "$out.err" 2>/dev/null | grep -E "definition of _?sleep$" \
    | sed "s#$LD: ##" | sed 's/^/        /'
}
link $K/sleeptest.exe -L$P
link $K/st_inst.exe

echo
echo "##### 3. they must differ #####"
cmp -s $K/sleeptest.exe $K/st_inst.exe \
  && echo "  IDENTICAL -- patched archive unused, do not deliver" \
  || echo "  DIFFER -- the new sleep.o is in sleeptest.exe"
file $K/sleeptest.exe | sed 's/^/  /'

echo
echo "##### 4. deliver #####"
cp $K/sleeptest.exe $D/sleeptest.exe
printf "  delivered %s b, matches: %s\n" "$(stat -c%s $D/sleeptest.exe)" \
  "$(cmp -s $D/sleeptest.exe $K/sleeptest.exe && echo yes || echo NO)"
printf "  /gg untouched: %s b\n" "$(stat -c%s $NL/libglosswos.a)"
echo DONE
