#!/bin/sh
# Build the three changed files, plus mallocglue (unchanged, but it is the
# caller that inherits the ENOMEM) and re-run the audit instrument on them.
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rl-build
B=/mnt/d/tmp/libgloss-ll-build
R=/mnt/d/tmp/Newlib_WarpOS-git/libgloss
NL=/gg/ppc-warpos/newlib/lib
K=/mnt/d/tmp/threefix
P=$K/patchlib
rm -rf $K; mkdir -p $K $P

cd $B || { echo "no build dir $B"; exit 1; }
INC="-I. -I$S/libgloss -I$NB/targ-include -I$S/newlib/libc/include"
NEW="malloc realloc getpass"

echo "##### 1. compile, warnings on #####"
fail=0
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
  grep -E 'error:|warning:' "$K/$b.warn.log" | head -8 | sed 's/^/      /'
  [ -f $K/$b.o ] || fail=1
done
[ $fail -eq 0 ] || { echo "  an object is missing, stopping"; exit 1; }

echo
echo "##### 2. the new symbol, and errno now reaching the allocator #####"
printf "  __memamiga_avail defined in malloc.o: %s\n" \
  "$(ppc-morphos-nm --defined-only $K/malloc.o | grep -c __memamiga_avail)"
printf "  realloc.o imports __memamiga_avail:   %s\n" \
  "$(ppc-morphos-nm --undefined-only $K/realloc.o | grep -c __memamiga_avail)"
for b in $NEW; do
  ppc-morphos-ar p $NL/libglosswos.a $b.o > $K/$b.old.o 2>/dev/null
  printf "  %-9s __errno imported: old %s  new %s   (old %s b, new %s b)\n" "$b" \
    "$(ppc-morphos-nm --undefined-only $K/$b.old.o 2>/dev/null | grep -c __errno)" \
    "$(ppc-morphos-nm --undefined-only $K/$b.o | grep -c __errno)" \
    "$([ -s $K/$b.old.o ] && stat -c%s $K/$b.old.o || echo ABSENT)" \
    "$(stat -c%s $K/$b.o)"
done
echo "  the errno constants now in the instruction stream:"
printf "    malloc.o   li 12 (ENOMEM) %s   li 22 (EINVAL) %s\n" \
  "$(ppc-morphos-objdump -d $K/malloc.o | grep -cE '\bli\s+r[0-9]+,12\b')" \
  "$(ppc-morphos-objdump -d $K/malloc.o | grep -cE '\bli\s+r[0-9]+,22\b')"
printf "    realloc.o  li 22 (EINVAL) %s\n" \
  "$(ppc-morphos-objdump -d $K/realloc.o | grep -cE '\bli\s+r[0-9]+,22\b')"
printf "    getpass.o  li 25 (ENOTTY) %s   Close called %s\n" \
  "$(ppc-morphos-objdump -d $K/getpass.o | grep -cE '\bli\s+r[0-9]+,25\b')" \
  "$(ppc-morphos-objdump -d $K/getpass.o | grep -cE '\bli\s+r[0-9]+,-36\b')"

echo
echo "##### 3. the audit instrument on the three files again #####"
python3 -I /mnt/d/tmp/reaudit3.py

echo
echo "##### 4. patched archive, NOT installed #####"
cp $NL/libglosswos.a $K/patched.a
( cd $K && ppc-morphos-ar r patched.a malloc.o realloc.o getpass.o ) 2>&1 | sed 's|^|    |'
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
ppc-morphos-nm $NL/libglosswos.a 2>/dev/null | awk '$2=="T"||$2=="D"||$2=="B"{print $3}' | sort -u > $K/s_i
ppc-morphos-nm $P/libglosswos.a  2>/dev/null | awk '$2=="T"||$2=="D"||$2=="B"{print $3}' | sort -u > $K/s_n
printf "  globals installed %s  patched %s\n" "$(wc -l < $K/s_i)" "$(wc -l < $K/s_n)"
echo "  lost:";   comm -23 $K/s_i $K/s_n | sed 's/^/      /'
echo "  gained:"; comm -13 $K/s_i $K/s_n | sed 's/^/      /'
echo DONE
