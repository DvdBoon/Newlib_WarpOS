#!/bin/sh
# Build the four guarded files. There is no probe for these: reaching the guard
# needs strdup() to fail, and __stdiowin.c:52-57 is its only NULL path.
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rl-build
B=/mnt/d/tmp/libgloss-ll-build
R=/mnt/d/tmp/Newlib_WarpOS-git/libgloss
NL=/gg/ppc-warpos/newlib/lib
K=/mnt/d/tmp/guardfix
P=$K/patchlib
rm -rf $K; mkdir -p $K $P

cd $B || { echo "no build dir $B"; exit 1; }
INC="-I. -I$S/libgloss -I$NB/targ-include -I$S/newlib/libc/include"
NEW="chmod chown dir popen"

echo "##### 1. compile, warnings on #####"
fail=0
for b in $NEW; do
  ppc-morphos-gcc --specs=warpup -O2 -mrelocatable $INC -c "$R/$b.c" -o "$K/$b.o" \
    > "$K/$b.log" 2>&1
  rc=$?
  ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -Wall -Wextra $INC -c "$R/$b.c" \
    -o "$K/$b.warn.o" > "$K/$b.warn.log" 2>&1
  printf "  %-7s exit %s  %6s b  errors %s  warnings %s  HA=%s LO=%s\n" \
    "$b" "$rc" "$([ -f $K/$b.o ] && stat -c%s $K/$b.o || echo NONE)" \
    "$(grep -c 'error:' $K/$b.log)" "$(grep -c 'warning:' $K/$b.warn.log)" \
    "$(ppc-morphos-readelf -r $K/$b.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
    "$(ppc-morphos-readelf -r $K/$b.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
  grep -E 'error:|warning:' "$K/$b.warn.log" | head -6 | sed 's/^/      /'
  [ -f $K/$b.o ] || fail=1
done
[ $fail -eq 0 ] || { echo "  an object is missing, stopping"; exit 1; }

echo
echo "##### 2. the guard is in the instruction stream: one more branch #####"
for b in $NEW; do
  ppc-morphos-ar p $NL/libglosswos.a $b.o > $K/$b.old.o 2>/dev/null
  printf "  %-7s old %6s b  new %6s b   branches old %3s new %3s\n" "$b" \
    "$([ -s $K/$b.old.o ] && stat -c%s $K/$b.old.o || echo ABSENT)" \
    "$(stat -c%s $K/$b.o)" \
    "$(ppc-morphos-objdump -d $K/$b.old.o 2>/dev/null | grep -cE '\b(beq|bne|blt|bgt|ble|bge)\b')" \
    "$(ppc-morphos-objdump -d $K/$b.o 2>/dev/null | grep -cE '\b(beq|bne|blt|bgt|ble|bge)\b')"
done
echo "  imports unchanged (a NULL test adds no new symbol):"
for b in $NEW; do
  ppc-morphos-nm --undefined-only $K/$b.old.o 2>/dev/null | awk '{print $NF}' | sort > $K/u_o
  ppc-morphos-nm --undefined-only $K/$b.o | awk '{print $NF}' | sort > $K/u_n
  if diff -q $K/u_o $K/u_n > /dev/null 2>&1; then
    printf "    %-7s identical\n" "$b"
  else
    printf "    %-7s differs:\n" "$b"; diff $K/u_o $K/u_n | sed 's/^/        /'
  fi
done

echo
echo "##### 3. the audit instruments on the four files #####"
python3 -I /mnt/d/tmp/reauditguards.py

echo
echo "##### 4. patched archive, NOT installed #####"
cp $NL/libglosswos.a $K/patched.a
( cd $K && ppc-morphos-ar r patched.a chmod.o chown.o dir.o popen.o ) 2>&1 | sed 's|^|    |'
ppc-morphos-ranlib $K/patched.a
cp $K/patched.a $P/libglosswos.a
ppc-morphos-strip --strip-debug $P/libglosswos.a 2> $K/strip.err
ppc-morphos-ranlib $P/libglosswos.a
printf "  installed %s b / %s  ->  patched %s b / %s   HA=%s LO=%s debug %s\n" \
  "$(stat -c%s $NL/libglosswos.a)" "$(ppc-morphos-ar t $NL/libglosswos.a | wc -l)" \
  "$(stat -c%s $P/libglosswos.a)" "$(ppc-morphos-ar t $P/libglosswos.a | wc -l)" \
  "$(ppc-morphos-objdump -r $P/libglosswos.a 2>/dev/null | grep -c ADDR16_HA)" \
  "$(ppc-morphos-objdump -r $P/libglosswos.a 2>/dev/null | grep -c ADDR16_LO)" \
  "$(ppc-morphos-objdump -h $P/libglosswos.a 2>/dev/null | grep -cE '\.debug|\.stab')"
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
printf "  globals installed %s  patched %s\n" "$(wc -l < $K/s_i)" "$(wc -l < $K/s_n)"
echo "  lost:";   comm -23 $K/s_i $K/s_n | sed 's/^/      /'
echo "  gained:"; comm -13 $K/s_i $K/s_n | sed 's/^/      /'
echo DONE
