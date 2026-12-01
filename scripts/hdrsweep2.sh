#!/bin/sh
# Extend the sweep to the Amiga trees on the include path.
#
# I excluded them first time round on the ground that they "need #pragma pack
# and a particular include order", so a standalone failure would not be
# evidence of a defect.  HE CORRECTED THAT: #pragma pack is only needed for
# AmigaOS STRUCTS -- it changes layout, not whether the file parses.  So
# standalone compilability is a fair question for these trees too, and the
# exclusion had no basis.
#
# Same harness, same four known answers including one that MUST fail.
export PATH=/gg/bin:$PATH
W=/mnt/d/tmp/hdrsweep2
rm -rf $W; mkdir -p $W

try() {
  printf '#include <%s>\nint main(void){ return 0; }\n' "$1" > $W/t.c
  ppc-morphos-gcc --specs=warpup -O2 -c $W/t.c -o $W/t.o > $W/t.log 2>&1
  grep -c 'error:' $W/t.log
}

echo "##### known answers #####"
bad=0
for pair in "stdio.h:0" "exec/types.h:0" "nosuchheader_xyz.h:FAIL"; do
  h=${pair%%:*}; want=${pair##*:}
  n=$(try "$h")
  if [ "$want" = FAIL ]; then
    [ "$n" -gt 0 ] && v="OK  " || { v="WRONG"; bad=1; }
    printf "  %s %-22s must FAIL, errors=%s\n" "$v" "$h" "$n"
  else
    [ "$n" = 0 ] && v="OK  " || { v="NOTE "; }
    printf "  %s %-22s expected clean, errors=%s\n" "$v" "$h" "$n"
  fi
done
[ $bad = 0 ] || { echo "  the failing control did not fail - harness untrustworthy"; exit 1; }

for D in /gg/ppc-warpos/os-includeppc /gg/ppc-warpos/include /gg/ppc-warpos/netinclude; do
  [ -d "$D" ] || { printf "\n##### %s : not a directory #####\n" "$D"; continue; }
  echo
  printf "##### %s #####\n" "$D"
  ( cd $D && find . -name '*.h' | sed 's|^\./||' | sort ) > $W/list.txt
  tot=$(wc -l < $W/list.txt)
  : > $W/f.txt
  while read h; do
    n=$(try "$h")
    [ "$n" = 0 ] || printf "%s\t%s\t%s\n" "$h" "$n" \
      "$(grep -m1 'error:' $W/t.log | sed 's|.*error: ||' | cut -c1-54)" >> $W/f.txt
  done < $W/list.txt
  f=$(wc -l < $W/f.txt)
  printf "  %s headers: %s clean, %s failing\n" "$tot" "$((tot-f))" "$f"
  if [ "$f" -gt 0 ]; then
    echo "  --- grouped by first error ---"
    cut -f3 $W/f.txt | sort | uniq -c | sort -rn | head -12 \
      | awk '{ c=$1; $1=""; printf "  %4s  %s\n", c, substr($0,2) }'
    echo "  --- the ten with the most errors ---"
    sort -t"$(printf '\t')" -k2,2nr $W/f.txt | head -10 \
      | awk -F"\t" '{ printf "    %-30s %4s  %s\n", $1, $2, $3 }'
    cp $W/f.txt "$W/fail_$(basename $D).txt"
  fi
done

echo
echo "##### lists kept in $W #####"
ls -1 $W/fail_* 2>/dev/null | sed 's/^/  /'
