#!/bin/sh
# Three symbols came out unresolved: __collate_load_error, __collate_range_cmp
# and regfree.  regfree is defined by regfree.o itself -- the comparison was
# against the INSTALLED archives, so a symbol the new set defines looks missing.
# __collate_range_cmp is in collcmp.c, which I did not compile.  And section 6
# filtered on T only, so a DATA symbol like __collate_load_error would have
# been invisible.  Settle all three.
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rl-build
P=$S/newlib/libc/posix
W=/mnt/d/tmp/regexprobe2
rm -rf $W; mkdir -p $W
B=$NB/libc/posix

DEFS='-DPACKAGE_NAME="newlib" -DPACKAGE_TARNAME="newlib" -DPACKAGE_VERSION="3.2.0" -DPACKAGE_BUGREPORT="" -DPACKAGE_URL=""'
BASE='-fno-builtin -DMISSING_SYSCALL_NAMES -DHAVE_INIT_FINI --specs=warpup -O2 -mrelocatable -DMALLOC_PROVIDED'

echo "##### 1. compile the whole set, collcmp.c included this time #####"
SET="regcomp regexec regfree regerror collate collcmp"
tot=0; warn=0
for f in $SET; do
  [ -f $P/$f.c ] || { printf "  %-10s NO SUCH SOURCE\n" "$f.c"; continue; }
  ( cd $B && ppc-morphos-gcc $DEFS -I. -I$P -I$S/newlib/libc/include $BASE \
      -Wall -Wextra -c $P/$f.c -o $W/$f.o ) > $W/$f.log 2>&1
  sz=$([ -f $W/$f.o ] && stat -c%s $W/$f.o || echo 0)
  w=$(grep -c 'warning:' $W/$f.log)
  tot=$((tot+sz)); warn=$((warn+w))
  printf "  %-10s %7s b  errors %s  warnings %s\n" "$f.c" \
    "$([ "$sz" = 0 ] && echo FAILED || echo $sz)" \
    "$(grep -c 'error:' $W/$f.log)" "$w"
done
printf "  TOTAL %s b across %s objects, %s warnings\n" "$tot" \
  "$(ls -1 $W/*.o 2>/dev/null | wc -l)" "$warn"

echo
echo "##### 2. EVERY symbol the set defines, not just T #####"
for f in $SET; do
  [ -f $W/$f.o ] || continue
  printf "  %-10s %s\n" "$f.o" \
    "$(ppc-morphos-nm --defined-only $W/$f.o 2>/dev/null | awk '{print $2":"$3}' | tr '\n' ' ')"
done

echo
echo "##### 3. what is STILL unresolved, against /gg PLUS this new set #####"
U=$(for f in $SET; do [ -f $W/$f.o ] && ppc-morphos-nm --undefined-only $W/$f.o 2>/dev/null | awk '{print $NF}'; done | sort -u)
NEW=$(for f in $SET; do [ -f $W/$f.o ] && ppc-morphos-nm --defined-only $W/$f.o 2>/dev/null | awk '{print $3}'; done | sort -u)
GG=$(awk '{ t=$(NF-1); n=$NF; if (t!="U"&&t!="w"&&t!="v"&&t!="?") print n }' \
       /mnt/d/tmp/undefsweep/raw.txt 2>/dev/null | sort -u)
HAVE=$(printf '%s\n%s\n' "$NEW" "$GG" | sort -u)
miss=$(comm -23 <(printf '%s\n' "$U" | grep .) <(printf '%s\n' "$HAVE" | grep .))
printf "  undefined in the set: %s   still missing: %s\n" \
  "$(printf '%s\n' "$U" | grep -c .)" "$(printf '%s\n' "$miss" | grep -c .)"
printf "      %s\n" "${miss:-NOTHING - the set closes against the installed archives}"

echo
echo "##### 4. the warnings, by kind and by file -- the port's rule is ZERO #####"
printf "  kinds: %s\n" "$(grep -ho '\[-W[a-z-]*\]' $W/*.log 2>/dev/null | sort | uniq -c | tr -s ' ' | paste -sd' ' -)"
echo "  which FILE each warning is really in (engine.c is #included by regexec.c):"
grep -h 'warning:' $W/*.log 2>/dev/null | sed 's|.*/\([a-z]*\.c\):.*|\1|' \
  | sort | uniq -c | sed 's/^/      /'

echo
echo "##### 5. a user program must be able to use it: does regex.h compile alone? #####"
printf '#include <regex.h>\nint main(void){ regex_t r; return regcomp(&r, "^[yY]", 0); }\n' > $W/use.c
ppc-morphos-gcc --specs=warpup -O2 -Wall -Wextra -c $W/use.c -o $W/use.o > $W/use.log 2>&1
printf "  exit %s  %s b  errors %s  warnings %s\n" "$?" \
  "$([ -f $W/use.o ] && stat -c%s $W/use.o || echo NONE)" \
  "$(grep -c 'error:' $W/use.log)" "$(grep -c 'warning:' $W/use.log)"
grep -E 'error:|warning:' $W/use.log | head -5 | sed 's/^/    /'
printf "  it needs: %s\n" \
  "$(ppc-morphos-nm --undefined-only $W/use.o 2>/dev/null | awk '{print $NF}' | tr '\n' ' ')"
