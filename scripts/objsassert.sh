#!/bin/sh
R=/mnt/d/tmp/Newlib_WarpOS-git
NL=/gg/ppc-warpos/newlib/lib
AR=/home/dennis/bu-ppc-install/bin/ppc-warpos-ar
W=/mnt/d/tmp/objsassert; rm -rf $W; mkdir -p $W

sed -n '/^OBJS/,/[^\\]$/p' $R/newlib/warpos/libglosswos/Makefile \
  | grep -oE '[a-z_0-9]+\.o' | sort -u > $W/objs.txt
$AR t $NL/libglosswos.a | sort -u > $W/mem.txt
printf "  OBJS names %s   archive members %s\n" "$(wc -l < $W/objs.txt)" "$(wc -l < $W/mem.txt)"
printf "  named but NOT a member : %s\n" "$(comm -23 $W/objs.txt $W/mem.txt | tr '\n' ' ')"
printf "  member but NOT named   : %s\n" "$(comm -13 $W/objs.txt $W/mem.txt | tr '\n' ' ')"
if [ -n "$(comm -3 $W/objs.txt $W/mem.txt)" ]; then
  echo "  ASSERT FAILED -- lists differ."; exit 1; fi
printf "  ASSERT PASSED: exact match, %s and %s\n" "$(wc -l < $W/objs.txt)" "$(wc -l < $W/mem.txt)"

printf "  dirent.h repo vs installed : %s\n" \
  "$(cmp -s $R/newlib/include/dirent.h /gg/ppc-warpos/newlib/include/dirent.h && echo identical || echo DIFFERS)"
printf "  \$Id expansions in scandir.c: %s (must be 0)\n" "$(grep -c '\$Id:' $R/libgloss/scandir.c)"
printf "  Makefile.libgloss wildcard picks scandir.c: %s\n" \
  "$(grep -c 'wildcard' $R/Makefile.libgloss)"
