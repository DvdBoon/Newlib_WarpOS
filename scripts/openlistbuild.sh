#!/bin/sh
# Build the four changed files that close the open libgloss list.
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rl-build
B=/mnt/d/tmp/libgloss-ll-build
R=/mnt/d/tmp/Newlib_WarpOS-git/libgloss
NL=/gg/ppc-warpos/newlib/lib
K=/mnt/d/tmp/openlistfix
P=$K/patchlib
rm -rf $K; mkdir -p $K $P

cd $B || { echo "no build dir $B"; exit 1; }
INC="-I. -I$S/libgloss -I$NB/targ-include -I$S/newlib/libc/include"
NEW="usleep bsdsocket dup dup2 pclose"

echo "##### 1. compile, warnings on #####"
fail=0
for b in $NEW; do
  ppc-morphos-gcc --specs=warpup -O2 -mrelocatable $INC -c "$R/$b.c" -o "$K/$b.o" \
    > "$K/$b.log" 2>&1
  rc=$?
  ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -Wall -Wextra $INC -c "$R/$b.c" \
    -o "$K/$b.warn.o" > "$K/$b.warn.log" 2>&1
  printf "  %-11s exit %s  %6s b  errors %s  warnings %s  HA=%s LO=%s\n" \
    "$b" "$rc" "$([ -f $K/$b.o ] && stat -c%s $K/$b.o || echo NONE)" \
    "$(grep -c 'error:' $K/$b.log)" "$(grep -c 'warning:' $K/$b.warn.log)" \
    "$(ppc-morphos-readelf -r $K/$b.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
    "$(ppc-morphos-readelf -r $K/$b.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
  grep -E 'error:|warning:' "$K/$b.warn.log" | head -6 | sed 's/^/      /'
  [ -f $K/$b.o ] || fail=1
done
[ $fail -eq 0 ] || { echo "  an object is missing, stopping"; exit 1; }

echo
echo "##### 2. what changed in the instruction stream #####"
for b in $NEW; do
  ppc-morphos-ar p $NL/libglosswos.a $b.o > $K/$b.old.o 2>/dev/null
  printf "  %-11s old %6s b  new %6s b\n" "$b" \
    "$([ -s $K/$b.old.o ] && stat -c%s $K/$b.old.o || echo ABSENT)" \
    "$(stat -c%s $K/$b.o)"
done
echo "  usleep.o must LOSE its raise import, and bsdsocket.o its 256-byte bss:"
printf "    usleep    raise imported:  old %s  new %s\n" \
  "$(ppc-morphos-nm --undefined-only $K/usleep.old.o 2>/dev/null | grep -c raise)" \
  "$(ppc-morphos-nm --undefined-only $K/usleep.o | grep -c raise)"
printf "    bsdsocket .bss size:       old %s  new %s\n" \
  "$(ppc-morphos-size -A $K/bsdsocket.old.o 2>/dev/null | awk '$1==".bss"{print $2}')" \
  "$(ppc-morphos-size -A $K/bsdsocket.o 2>/dev/null | awk '$1==".bss"{print $2}')"
echo "  dup/dup2 must still call CloseSocket and Errno (both, once each path):"
for b in dup dup2; do
  printf "    %-5s CloseSocket %s  Errno %s\n" "$b" \
    "$(ppc-morphos-nm --undefined-only $K/$b.o | grep -c CloseSocket)" \
    "$(ppc-morphos-nm --undefined-only $K/$b.o | grep -c Errno)"
done
echo "  pclose must now import errno:"
printf "    pclose    __errno: %s   fclose: %s\n" \
  "$(ppc-morphos-nm --undefined-only $K/pclose.o | grep -c __errno)" \
  "$(ppc-morphos-nm --undefined-only $K/pclose.o | grep -c fclose)"

echo
echo "##### 3. patched archive, NOT installed #####"
cp $NL/libglosswos.a $K/patched.a
( cd $K && ppc-morphos-ar r patched.a usleep.o bsdsocket.o dup.o dup2.o pclose.o ) \
  2>&1 | sed 's|^|    |'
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
echo "##### 4. exactly five members differ #####"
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
