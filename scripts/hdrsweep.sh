#!/bin/sh
# Does every installed C header compile on its own?  Two of the two I touched
# today did not (ndbm.h 3 errors, regex.h 1), and that was everything I had
# looked at -- not a sample.  This enumerates the population.
#
# SCOPE: /gg/ppc-warpos/newlib/include, recursively, excluding include/c++
# (those need a C++ compile).  That is the C library's own surface and what
# the port owns.  The Amiga trees on the include path -- os-includeppc,
# include, netinclude -- are deliberately NOT swept: those headers are known to
# need #pragma pack and a particular include order, so a standalone failure
# there is not evidence of a defect.  Saying so rather than quietly counting
# them.
#
# KNOWN ANSWERS FIRST, including one that must FAIL: a harness that reports
# everything clean may not be compiling at all.
export PATH=/gg/bin:$PATH
I=/gg/ppc-warpos/newlib/include
W=/mnt/d/tmp/hdrsweep
rm -rf $W; mkdir -p $W
cd $W || exit 1

try() {  # relative header path -> prints error count
  printf '#include <%s>\nint main(void){ return 0; }\n' "$1" > $W/t.c
  ppc-morphos-gcc --specs=warpup -O2 -c $W/t.c -o $W/t.o > $W/t.log 2>&1
  grep -c 'error:' $W/t.log
}

echo "##### 1. KNOWN ANSWERS - three must be clean, one MUST fail #####"
bad=0
for pair in "stdio.h:0" "stdlib.h:0" "ndbm.h:0" "regex.h:0" "nosuchheader_xyz.h:FAIL"; do
  h=${pair%%:*}; want=${pair##*:}
  n=$(try "$h")
  if [ "$want" = FAIL ]; then
    if [ "$n" -gt 0 ]; then v="OK  "; else v="WRONG"; bad=1; fi
    printf "  %s %-24s must FAIL, errors=%s\n" "$v" "$h" "$n"
  else
    if [ "$n" = 0 ]; then v="OK  "; else v="WRONG"; bad=1; fi
    printf "  %s %-24s must be clean, errors=%s\n" "$v" "$h" "$n"
  fi
done
[ $bad = 0 ] || { echo "  A KNOWN ANSWER IS WRONG - the harness is not trustworthy"; exit 1; }
echo "  all four reproduced"

echo
echo "##### 2. the population #####"
( cd $I && find . -name '*.h' ! -path './c++/*' | sed 's|^\./||' | sort ) > $W/all.txt
printf "  %s headers under %s (c++ excluded)\n" "$(wc -l < $W/all.txt)" "$I"

echo
echo "##### 3. compile a bare include of each #####"
: > $W/clean.txt; : > $W/fail.txt
while read h; do
  n=$(try "$h")
  if [ "$n" = 0 ]; then
    echo "$h" >> $W/clean.txt
  else
    first=$(grep -m1 'error:' $W/t.log | sed 's|.*error: ||' | cut -c1-58)
    printf "%s\t%s\t%s\n" "$h" "$n" "$first" >> $W/fail.txt
  fi
done < $W/all.txt
printf "  clean %s   failing %s   of %s\n" \
  "$(wc -l < $W/clean.txt)" "$(wc -l < $W/fail.txt)" "$(wc -l < $W/all.txt)"

echo
echo "##### 4. the failures, each with its FIRST error #####"
sort -t"$(printf '\t')" -k2,2nr $W/fail.txt \
  | awk -F"\t" '{ printf "  %-26s %3s  %s\n", $1, $2, $3 }'

echo
echo "##### 5. grouped by first error, to separate patterns from one-offs #####"
awk -F"\t" '{print $3}' $W/fail.txt | sort | uniq -c | sort -rn \
  | awk '{ c=$1; $1=""; printf "  %3s  %s\n", c, substr($0,2) }'

echo
echo "##### 6. how many are top-level vs in a subdirectory #####"
printf "  failing at the top level      : %s\n" "$(cut -f1 $W/fail.txt | grep -cv '/')"
printf "  failing under sys/ machine/ etc: %s\n" "$(cut -f1 $W/fail.txt | grep -c '/')"
echo "  (an internal header in a subdirectory may never be included directly;"
echo "   a top-level one is what a program reaches for)"
printf "\n  lists: %s/fail.txt %s/clean.txt\n" "$W" "$W"
