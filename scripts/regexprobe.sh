#!/bin/sh
# Can this toolchain compile newlib's regex, and what does it need?
# Read-only reconnaissance: nothing is installed, no archive is touched.
#
# The whole libc/posix directory is unbuilt in this port, so these files have
# never been through this compiler.  The question is not whether the code is
# good -- it is upstream's -- but what it drags in.
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rl-build
P=$S/newlib/libc/posix
W=/mnt/d/tmp/regexprobe
rm -rf $W; mkdir -p $W

DEFS='-DPACKAGE_NAME="newlib" -DPACKAGE_TARNAME="newlib" -DPACKAGE_VERSION="3.2.0" -DPACKAGE_BUGREPORT="" -DPACKAGE_URL=""'
BASE='-fno-builtin -DMISSING_SYSCALL_NAMES -DHAVE_INIT_FINI --specs=warpup -O2 -mrelocatable -DMALLOC_PROVIDED'

echo "##### 1. is regex.h installed, and where on the path? #####"
for d in /gg/ppc-warpos/newlib/include /gg/ppc-warpos/include /gg/include /gg/includestd; do
  printf "  %-34s %s\n" "$d/regex.h" \
    "$(stat -c%s $d/regex.h 2>/dev/null || echo absent)"
done
printf "  upstream newlib copy: %s b\n" "$(stat -c%s $S/newlib/libc/include/regex.h 2>/dev/null || echo absent)"
printf "  installed == upstream: %s\n" \
  "$(cmp -s /gg/ppc-warpos/newlib/include/regex.h $S/newlib/libc/include/regex.h 2>/dev/null && echo yes || echo 'no / absent')"

echo
echo "##### 2. does the build tree even have a libc/posix directory? #####"
printf "  %s: %s\n" "$NB/libc/posix" \
  "$([ -d $NB/libc/posix ] && echo exists || echo 'absent - compiling from the source dir instead')"
B=$NB/libc/posix
[ -d "$B" ] || B=$NB/libc/stdlib
printf "  compiling from: %s\n" "$B"

echo
echo "##### 3. compile each one, warnings on #####"
printf "  %-12s %7s  %6s  %8s  %s\n" file bytes errors warnings "HA/LO"
tot=0
for f in regcomp regexec regfree regerror collate; do
  ( cd $B && ppc-morphos-gcc $DEFS -I. -I$P -I$S/newlib/libc/include $BASE \
      -Wall -Wextra -c $P/$f.c -o $W/$f.o ) > $W/$f.log 2>&1
  sz=$([ -f $W/$f.o ] && stat -c%s $W/$f.o || echo 0)
  tot=$((tot+sz))
  printf "  %-12s %7s  %6s  %8s  %s/%s\n" "$f.c" \
    "$([ "$sz" = 0 ] && echo FAILED || echo $sz)" \
    "$(grep -c 'error:' $W/$f.log)" "$(grep -c 'warning:' $W/$f.log)" \
    "$(ppc-morphos-readelf -r $W/$f.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
    "$(ppc-morphos-readelf -r $W/$f.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
  grep -E 'error:' $W/$f.log | head -4 | sed 's/^/        /'
done
printf "  total object bytes: %s\n" "$tot"

echo
echo "##### 4. the first few warnings, if any #####"
grep -h 'warning:' $W/*.log 2>/dev/null | sed 's|.*/||' | sort | uniq -c \
  | sort -rn | head -10 | sed 's/^/    /'
printf "  distinct warning kinds: %s\n" \
  "$(grep -ho '\[-W[a-z-]*\]' $W/*.log 2>/dev/null | sort -u | tr '\n' ' ')"

echo
echo "##### 5. what they would need from elsewhere #####"
cat $W/*.o > /dev/null 2>&1
U=$(for f in regcomp regexec regfree regerror collate; do
      [ -f $W/$f.o ] && ppc-morphos-nm --undefined-only $W/$f.o 2>/dev/null | awk '{print $NF}'
    done | sort -u)
printf "  undefined symbols across all of them (%s):\n" "$(printf '%s\n' "$U" | grep -c .)"
printf '%s\n' "$U" | tr '\n' ' ' | fold -w 72 -s | sed 's/^/      /'
echo "  --- which of those are NOT already defined under /gg ---"
D=$(awk '{ t=$(NF-1); n=$NF; if (t!="U"&&t!="w"&&t!="v"&&t!="?") print n }' \
      /mnt/d/tmp/undefsweep/raw.txt 2>/dev/null | sort -u)
miss=$(comm -23 <(printf '%s\n' "$U" | grep . ) <(printf '%s\n' "$D"))
printf "      %s\n" "${miss:-none - everything resolves against the installed archives}"

echo
echo "##### 6. what they define, i.e. what the library would gain #####"
for f in regcomp regexec regfree regerror collate; do
  [ -f $W/$f.o ] || continue
  printf "  %-12s %s\n" "$f.o" \
    "$(ppc-morphos-nm --defined-only $W/$f.o 2>/dev/null | awk '$2=="T"{print $3}' | tr '\n' ' ')"
done
