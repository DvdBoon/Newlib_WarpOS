#!/bin/sh
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rl-build
B=/mnt/d/tmp/libgloss-ll-build
R=/mnt/d/tmp/Newlib_WarpOS-git/libgloss
NL=/gg/ppc-warpos/newlib/lib
K=/mnt/d/tmp/utfix
P=$K/patchlib
rm -rf $K; mkdir -p $K $P
cd $B || { echo "no build dir"; exit 1; }
INC="-I. -I$S/libgloss -I$NB/targ-include -I$S/newlib/libc/include"

echo "##### 1. compile utime.c #####"
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable $INC -c $R/utime.c -o $K/utime.o \
  > $K/u.log 2>&1
rc=$?
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -Wall -Wextra $INC -c $R/utime.c \
  -o $K/u.warn.o > $K/u.warn.log 2>&1
printf "  exit %s  %s b  errors %s  warnings %s  HA=%s LO=%s\n" "$rc" \
  "$([ -f $K/utime.o ] && stat -c%s $K/utime.o || echo NONE)" \
  "$(grep -c 'error:' $K/u.log)" "$(grep -c 'warning:' $K/u.warn.log)" \
  "$(ppc-morphos-readelf -r $K/utime.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $K/utime.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
grep -E 'error:|warning:' $K/u.warn.log | head -8 | sed 's/^/      /'
[ -f $K/utime.o ] || exit 1

echo
echo "##### 2. it now imports the converter and the errno setter #####"
ppc-morphos-nm --undefined-only $K/utime.o | awk '{printf "      %s\n", $NF}' | sort
echo "  the OLD object, for comparison:"
T=$(mktemp -d); ( cd $T && ppc-morphos-ar x $NL/libglosswos.a utime.o )
ppc-morphos-nm --undefined-only $T/utime.o 2>/dev/null | awk '{printf "      %s\n", $NF}' | sort
printf "  old %s b -> new %s b\n" "$(stat -c%s $T/utime.o)" "$(stat -c%s $K/utime.o)"
rm -rf $T

echo
echo "##### 3. patched archive #####"
cp $NL/libglosswos.a $K/patched.a
( cd $K && ppc-morphos-ar r patched.a utime.o ) 2>&1 | sed 's|^|    |'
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
echo DONE
