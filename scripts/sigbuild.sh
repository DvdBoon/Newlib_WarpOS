#!/bin/sh
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rl-build
B=/mnt/d/tmp/libgloss-ll-build
R=/mnt/d/tmp/Newlib_WarpOS-git/libgloss
NL=/gg/ppc-warpos/newlib/lib
K=/mnt/d/tmp/sigfix
P=$K/patchlib
rm -rf $K; mkdir -p $K $P
cd $B || { echo "no build dir"; exit 1; }
INC="-I. -I$S/libgloss -I$NB/targ-include -I$S/newlib/libc/include"
NEW="select sleep"

echo "##### 1. compile, warnings on #####"
for b in $NEW; do
  ppc-morphos-gcc --specs=warpup -O2 -mrelocatable $INC -c "$R/$b.c" -o "$K/$b.o" \
    > "$K/$b.log" 2>&1
  rc=$?
  ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -Wall -Wextra $INC -c "$R/$b.c" \
    -o "$K/$b.warn.o" > "$K/$b.warn.log" 2>&1
  printf "  %-8s exit %s  %6s b  errors %s  warnings %s  HA=%s LO=%s\n" \
    "$b" "$rc" "$([ -f $K/$b.o ] && stat -c%s $K/$b.o || echo NONE)" \
    "$(grep -c 'error:' $K/$b.log)" "$(grep -c 'warning:' $K/$b.warn.log)" \
    "$(ppc-morphos-readelf -r $K/$b.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
    "$(ppc-morphos-readelf -r $K/$b.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
  grep -E 'error:|warning:' "$K/$b.warn.log" | head -6 | sed 's/^/      /'
done
for b in $NEW; do [ -f $K/$b.o ] || { echo "  missing object"; exit 1; }; done

echo
echo "##### 2. is the mask really in the instruction stream now? #####"
echo "  SIGBREAKF_CTRL_C is 0x00001000 (dos/dos.h). Looking for the immediate:"
for b in $NEW; do
  printf "    %-8s " "$b.o"
  ppc-morphos-objdump -d "$K/$b.o" 2>/dev/null | grep -c "1000" | tr '\n' ' '
  echo "lines mentioning 1000 in the disassembly"
done
echo "  (a count alone proves little -- the link check below is the real one)"

echo
echo "##### 3. patched archive #####"
cp $NL/libglosswos.a $K/patched.a
( cd $K && ppc-morphos-ar r patched.a select.o sleep.o ) 2>&1 | sed 's|^|    |'
ppc-morphos-ranlib $K/patched.a
cp $K/patched.a $P/libglosswos.a
ppc-morphos-strip --strip-debug $P/libglosswos.a 2>/dev/null
ppc-morphos-ranlib $P/libglosswos.a
printf "  installed %s b / %s members -> patched %s b / %s members\n" \
  "$(stat -c%s $NL/libglosswos.a)" "$(ppc-morphos-ar t $NL/libglosswos.a | wc -l)" \
  "$(stat -c%s $P/libglosswos.a)" "$(ppc-morphos-ar t $P/libglosswos.a | wc -l)"
printf "  patched HA=%s LO=%s\n" \
  "$(ppc-morphos-objdump -r $P/libglosswos.a 2>/dev/null | grep -c ADDR16_HA)" \
  "$(ppc-morphos-objdump -r $P/libglosswos.a 2>/dev/null | grep -c ADDR16_LO)"

echo
echo "##### 4. which members differ, and nothing lost #####"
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
printf "  globals %s -> %s\n" "$(wc -l < $K/s_i)" "$(wc -l < $K/s_n)"
echo "  lost:"; comm -23 $K/s_i $K/s_n | sed 's/^/      /'
echo DONE
