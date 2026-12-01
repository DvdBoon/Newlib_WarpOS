#!/bin/sh
export PATH=/gg/bin:$PATH
WL=/gg/ppc-warpos/lib
NL=/gg/ppc-warpos/newlib/lib

echo "##### 1. what debug sections are actually in there? #####"
T=/tmp/dbg; rm -rf $T; mkdir -p $T; cd $T
ppc-morphos-ar x $WL/libgccwos.a _divdi3.o 2>/dev/null
ppc-morphos-objdump -h _divdi3.o 2>/dev/null | grep -E "debug|Idx|^ +[0-9]+" | head -20 | sed 's/^/  /'

echo
echo "##### 2. sizes before #####"
for a in $WL/libgccwos.a $WL/libstdc++.a $WL/libsupc++.a $NL/libcwos.a $NL/libm.a $NL/libglosswos.a; do
  printf "  %-44s %9s\n" "$a" "$(stat -c%s $a)"
done

echo
echo "##### 3. strip debug info from each archive #####"
for a in $WL/libgccwos.a $WL/libstdc++.a $WL/libsupc++.a $NL/libcwos.a $NL/libm.a $NL/libglosswos.a; do
  before=$(stat -c%s $a)
  ppc-morphos-strip --strip-debug $a 2>/dev/null
  rc=$?
  ppc-morphos-ranlib $a 2>/dev/null
  after=$(stat -c%s $a)
  printf "  %-44s %9s -> %-9s strip rc=%s\n" "$(basename $a)" "$before" "$after" "$rc"
done

echo
echo "##### 4. are the archives still intact? #####"
for a in $WL/libgccwos.a $NL/libcwos.a; do
  printf "  %-30s members=%s  HA=%s LO=%s\n" "$(basename $a)" \
    "$(ppc-morphos-ar t $a 2>/dev/null | wc -l)" \
    "$(ppc-morphos-readelf -r $a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
    "$(ppc-morphos-readelf -r $a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
done
