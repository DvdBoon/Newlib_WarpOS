#!/bin/sh
# Compile the patched regex set.  The requirement is ZERO warnings and zero
# errors, and the same symbol surface as the unpatched build -- the fixes must
# change no interface.  Nothing is installed.
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rl-build
U=$S/newlib/libc/posix          # upstream, unpatched
P=/mnt/d/tmp/regexfix/src       # patched copy
W=/mnt/d/tmp/regexfix/out
rm -rf $W; mkdir -p $W/old $W/new
B=$NB/libc/posix

DEFS='-DPACKAGE_NAME="newlib" -DPACKAGE_TARNAME="newlib" -DPACKAGE_VERSION="3.2.0" -DPACKAGE_BUGREPORT="" -DPACKAGE_URL=""'
BASE='-fno-builtin -DMISSING_SYSCALL_NAMES -DHAVE_INIT_FINI --specs=warpup -O2 -mrelocatable -DMALLOC_PROVIDED'
SET="regcomp regexec regfree regerror collate collcmp"

echo "##### 1. unpatched, for comparison #####"
ow=0
for f in $SET; do
  ( cd $B && ppc-morphos-gcc $DEFS -I. -I$U -I$S/newlib/libc/include $BASE \
      -Wall -Wextra -c $U/$f.c -o $W/old/$f.o ) > $W/old/$f.log 2>&1
  ow=$((ow + $(grep -c 'warning:' $W/old/$f.log)))
done
printf "  warnings: %s\n" "$ow"

echo
echo "##### 2. patched - the requirement is ZERO #####"
printf "  %-10s %8s  %6s  %8s  %s\n" file bytes errors warnings HA/LO
nw=0; ne=0; tot=0
for f in $SET; do
  ( cd $B && ppc-morphos-gcc $DEFS -I$P -I. -I$S/newlib/libc/include $BASE \
      -Wall -Wextra -c $P/$f.c -o $W/new/$f.o ) > $W/new/$f.log 2>&1
  sz=$([ -f $W/new/$f.o ] && stat -c%s $W/new/$f.o || echo 0)
  w=$(grep -c 'warning:' $W/new/$f.log); e=$(grep -c 'error:' $W/new/$f.log)
  nw=$((nw+w)); ne=$((ne+e)); tot=$((tot+sz))
  printf "  %-10s %8s  %6s  %8s  %s/%s\n" "$f.c" \
    "$([ "$sz" = 0 ] && echo FAILED || echo $sz)" "$e" "$w" \
    "$(ppc-morphos-readelf -r $W/new/$f.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
    "$(ppc-morphos-readelf -r $W/new/$f.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
  grep -E 'error:|warning:' $W/new/$f.log | head -4 | sed 's/^/        /'
done
printf "  TOTAL %s b   errors %s   warnings %s   (was %s warnings)\n" \
  "$tot" "$ne" "$nw" "$ow"

echo
echo "##### 3. the symbol surface must be unchanged #####"
for tag in old new; do
  for f in $SET; do
    [ -f $W/$tag/$f.o ] && ppc-morphos-nm --defined-only $W/$tag/$f.o 2>/dev/null | awk '{print $2" "$3}'
  done | sort > $W/$tag.def
  for f in $SET; do
    [ -f $W/$tag/$f.o ] && ppc-morphos-nm --undefined-only $W/$tag/$f.o 2>/dev/null | awk '{print $NF}'
  done | sort -u > $W/$tag.und
done
printf "  defined   old %s  new %s  identical: %s\n" \
  "$(wc -l < $W/old.def)" "$(wc -l < $W/new.def)" \
  "$(cmp -s $W/old.def $W/new.def && echo yes || echo NO)"
printf "  undefined old %s  new %s  identical: %s\n" \
  "$(wc -l < $W/old.und)" "$(wc -l < $W/new.und)" \
  "$(cmp -s $W/old.und $W/new.und && echo yes || echo NO)"
diff $W/old.def $W/new.def | head -8 | sed 's/^/      def /'
diff $W/old.und $W/new.und | head -8 | sed 's/^/      und /'

echo
echo "##### 4. did the UL change alter the code, or only the types? #####"
for f in $SET; do
  o=$([ -f $W/old/$f.o ] && stat -c%s $W/old/$f.o || echo 0)
  n=$([ -f $W/new/$f.o ] && stat -c%s $W/new/$f.o || echo 0)
  printf "  %-10s %8s -> %8s  %s\n" "$f.o" "$o" "$n" \
    "$(cmp -s $W/old/$f.o $W/new/$f.o && echo identical || echo differs)"
done

echo
[ "$ne" = 0 ] && [ "$nw" = 0 ] \
  && echo "  CLEAN: 0 errors, 0 warnings across all six" \
  || { echo "  NOT CLEAN - $ne errors, $nw warnings still there"; exit 1; }
