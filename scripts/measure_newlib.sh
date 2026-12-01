#!/bin/sh
export PATH=/gg/bin:$PATH
B=/mnt/d/tmp/newlib-rel-build

echo "##### THE MEASUREMENT: hi/lo pairs, new vs prebuilt #####"
for a in $B/libc.a $B/libm.a /gg/ppc-warpos/newlib/lib/libcwos.a /gg/ppc-warpos/newlib/lib/libm.a; do
  ha=$(ppc-morphos-readelf -r $a 2>/dev/null | grep -c "R_PPC_ADDR16_HA")
  lo=$(ppc-morphos-readelf -r $a 2>/dev/null | grep -c "R_PPC_ADDR16_LO")
  printf "%-46s HA=%-6s LO=%s\n" "$a" "$ha" "$lo"
done

echo
echo "##### what relocation types ARE in the new libc.a? #####"
ppc-morphos-readelf -r $B/libc.a 2>/dev/null | awk '/^0/{print $3}' | sort | uniq -c | sort -rn

echo
echo "##### member count, new vs prebuilt #####"
printf "new libc.a      : %s members\n" "$(ppc-morphos-ar t $B/libc.a 2>/dev/null | wc -l)"
printf "prebuilt libcwos: %s members\n" "$(ppc-morphos-ar t /gg/ppc-warpos/newlib/lib/libcwos.a 2>/dev/null | wc -l)"

echo
echo "##### the two failures, verbatim #####"
grep -B6 "relocation cannot be done when using -mrelocatable" $B/make.log | head -24

echo
echo "##### all Error lines #####"
grep -n "Error [0-9]" $B/make.log

echo
echo "##### was libgloss part of this build at all? #####"
ls -d $B/libglosswos $B/libgloss 2>&1
grep -c "libgloss" $B/make.log
