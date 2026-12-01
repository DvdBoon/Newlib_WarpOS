#!/bin/sh
# Re-sweep os-includeppc (839 headers, 810 clean when first swept) and look at
# every failure individually.  Two of the 29 were the missing sys/utmp.h, which
# is now installed, so the count should have moved.
#
# NOTE ON THE BLOCKED DIRECTORY: this COMPILES headers by path from find and
# reads only the compiler's own error text.  It does not open any header to
# read a signature, which is what the inline/-over-clib rule is about.  Where a
# diagnosis would need the contents of one of those files, I stop and say so
# rather than route around the rule.
export PATH=/gg/bin:$PATH
D=/gg/ppc-warpos/os-includeppc
W=/mnt/d/tmp/ossweep
rm -rf $W; mkdir -p $W

echo "##### 0. failing control first #####"
printf '#include <nosuchheader_xyz.h>\nint main(void){ return 0; }\n' > $W/c.c
ppc-morphos-gcc --specs=warpup -O2 -c $W/c.c -o $W/c.o > $W/c.log 2>&1
printf "  errors %s (must be non-zero)\n" "$(grep -c 'error:' $W/c.log)"
[ "$(grep -c 'error:' $W/c.log)" -gt 0 ] || exit 1

echo
echo "##### 1. sweep #####"
( cd $D && find . -name '*.h' | sed 's|^\./||' | sort ) > $W/all.txt
: > $W/fail.txt
while read h; do
  printf '#include <%s>\nint main(void){ return 0; }\n' "$h" > $W/t.c
  ppc-morphos-gcc --specs=warpup -O2 -c $W/t.c -o $W/t.o > $W/t.log 2>&1
  n=$(grep -c 'error:' $W/t.log)
  [ "$n" = 0 ] || printf "%s\t%s\t%s\n" "$h" "$n" \
    "$(grep -m1 'error:' $W/t.log | sed 's|.*error: ||' | cut -c1-56)" >> $W/fail.txt
done < $W/all.txt
t=$(wc -l < $W/all.txt); f=$(wc -l < $W/fail.txt)
printf "  %s headers: %s clean, %s failing   (first sweep: 810 clean, 29 failing)\n" \
  "$t" "$((t-f))" "$f"

echo
echo "##### 2. every failure, worst first #####"
sort -t"$(printf '\t')" -k2,2nr $W/fail.txt \
  | awk -F"\t" '{ printf "  %-34s %4s  %s\n", $1, $2, $3 }'

echo
echo "##### 3. grouped by first error #####"
cut -f3 $W/fail.txt | sort | uniq -c | sort -rn \
  | awk '{ c=$1; $1=""; printf "  %4s  %s\n", c, substr($0,2) }'

echo
echo "##### 4. the ones that reference an ABSENT file - the only kind an"
echo "#####    include cannot fix, so worth separating"
grep 'No such file' $W/fail.txt | while IFS="$(printf '\t')" read h n e; do
  miss=$(printf '%s' "$e" | sed 's/: No such.*//')
  base=$(basename "$miss")
  found=$(find /gg -name "$base" 2>/dev/null | head -3 | tr '\n' ' ')
  printf "  %-34s wants %-28s found: %s\n" "$h" "$miss" "${found:-NOWHERE}"
done

echo
echo "##### 5. does exec/types.h first clear the ULONG/APTR/WORD family? #####"
for h in $(cut -f1 $W/fail.txt); do
  e=$(grep "^$h	" $W/fail.txt | cut -f3)
  case "$e" in
    *ULONG*|*APTR*|*WORD*)
      printf '#include <exec/types.h>\n#include <%s>\nint main(void){ return 0; }\n' "$h" > $W/t.c
      ppc-morphos-gcc --specs=warpup -O2 -c $W/t.c -o $W/t.o > $W/t.log 2>&1
      printf "  %-34s bare %4s -> with exec/types.h %4s\n" "$h" \
        "$(grep "^$h	" $W/fail.txt | cut -f2)" "$(grep -c 'error:' $W/t.log)"
      ;;
  esac
done
