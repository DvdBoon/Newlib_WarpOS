#!/bin/sh
# List every DISTINCT warning site in the regex set with its source line, so
# each one can be judged on its own.  A sign-compare is sometimes a real bug
# and sometimes a type mismatch in code that cannot overflow; a blanket cast
# would hide the first kind.  Read-only.
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rl-build
P=$S/newlib/libc/posix
W=/mnt/d/tmp/regexwarn
rm -rf $W; mkdir -p $W
B=$NB/libc/posix

DEFS='-DPACKAGE_NAME="newlib" -DPACKAGE_TARNAME="newlib" -DPACKAGE_VERSION="3.2.0" -DPACKAGE_BUGREPORT="" -DPACKAGE_URL=""'
BASE='-fno-builtin -DMISSING_SYSCALL_NAMES -DHAVE_INIT_FINI --specs=warpup -O2 -mrelocatable -DMALLOC_PROVIDED'

for f in regcomp regexec; do
  ( cd $B && ppc-morphos-gcc $DEFS -I. -I$P -I$S/newlib/libc/include $BASE \
      -Wall -Wextra -c $P/$f.c -o $W/$f.o ) > $W/$f.log 2>&1
done

echo "##### every distinct warning site, with the line it is on #####"
grep -h 'warning:' $W/regcomp.log $W/regexec.log 2>/dev/null \
  | sed 's|.*/\([a-z]*\.c\):\([0-9]*\):\([0-9]*\): warning: \(.*\)|\1 \2 \3 \4|' \
  | sort -u -k1,1 -k2,2n -k3,3n > $W/sites.txt
printf "  %s distinct sites\n\n" "$(wc -l < $W/sites.txt)"
while read file line col msg; do
  printf "  --- %s:%s:%s\n" "$file" "$line" "$col"
  printf "      %s\n" "$(echo "$msg" | cut -c1-96)"
  sed -n "${line}p" "$P/$file" | sed 's/^[[:space:]]*/      | /'
done < $W/sites.txt

echo
echo "##### the declarations behind the recurring types #####"
echo "  --- sop, in regex2.h ---"
grep -n 'typedef.*sop\|define.*sop\b' $P/regex2.h | sed 's/^/      /'
echo "  --- the struct members those comparisons use ---"
grep -nE '(sop|size_t|long)[[:space:]]+[a-z_]+;' $P/regex2.h | head -20 | sed 's/^/      /'
