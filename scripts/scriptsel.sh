#!/bin/sh
# Put the build system and the hardware tests in git.  Three mechanical rules,
# one pass each.
T=/mnt/d/tmp
R=/mnt/d/tmp/Newlib_WarpOS-git
MEM="/mnt/c/Users/Dennis van der Boon/.claude/projects/D--tmp/memory"
W=/mnt/d/tmp/scriptsel; rm -rf $W; mkdir -p $W
cd $T || exit 1

grep -l "ppc-morphos-ar r\|ppc-morphos-ranlib\|cp .*/gg/" *.sh 2>/dev/null | sort > $W/r1.txt
grep -l "mrelocatable" *.sh 2>/dev/null | sort > $W/r2.txt
# one pass over the notes instead of a grep per candidate file
grep -hoE '[A-Za-z0-9_.-]+\.(sh|py)' "$MEM"/*.md 2>/dev/null | sort -u > $W/named.txt
: > $W/r3.txt
while read f; do [ -f "$T/$f" ] && echo "$f" >> $W/r3.txt; done < $W/named.txt
sort -u $W/r3.txt -o $W/r3.txt
printf "rule 1 (installs into /gg): %s\nrule 2 (-mrelocatable):     %s\nrule 3 (named in notes):    %s of %s mentioned\n" \
  "$(wc -l < $W/r1.txt)" "$(wc -l < $W/r2.txt)" "$(wc -l < $W/r3.txt)" "$(wc -l < $W/named.txt)"
cat $W/r1.txt $W/r2.txt $W/r3.txt | sort -u > $W/all.txt
printf "UNION: %s scripts\n" "$(wc -l < $W/all.txt)"

mkdir -p $R/scripts $R/tests
while read f; do cp "$T/$f" "$R/scripts/$f"; done < $W/all.txt
cp $T/gcctest/*.c $R/tests/ 2>/dev/null
printf "staged: scripts/ %s   tests/ %s   bytes %s\n" \
  "$(ls -1 $R/scripts | wc -l)" "$(ls -1 $R/tests | wc -l)" \
  "$(cat $R/scripts/* $R/tests/* 2>/dev/null | wc -c)"

echo
echo "--- the key recipes must be in there ---"
for k in libgloss_build.sh sigmaskbuild.sh regexfixbuild.sh regexinstall.sh regextestbuild.sh \
         undefsweep.sh errnoaudit.py errnoaudit2.py newlibpass.py; do
  printf "  %-22s %s\n" "$k" "$([ -f $R/scripts/$k ] && echo yes || echo MISSING)"
done

echo
echo "--- commit ---"
cd $R || exit 1
git add scripts tests
git commit -F /mnt/d/tmp/scriptsmsg.txt 2>&1 | tail -4
printf "  tracked files now: %s\n" "$(git ls-files | wc -l)"
printf "  build files now:   %s\n" "$(git ls-files | grep -cE 'Makefile|configure|\.am$|\.mk$|\.sh$|\.py$')"
printf "  tests now:         %s\n" "$(git ls-files | grep -cE '^tests/')"
echo
echo "--- what stayed out of the commit ---"
git status --porcelain | grep '^??' | sed 's/^/  /'
