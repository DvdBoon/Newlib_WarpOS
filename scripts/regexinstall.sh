#!/bin/sh
# Install the six patched regex objects into libcwos.a.  This ADDS members
# (611 -> 617), so the check is that NONE of the existing 611 changes.
# Named lib_a-*.o to match every other member in that archive.
# INSTALL AND VERIFY ONLY - the probe is a separate step.
export PATH=/gg/bin:$PATH
NL=/gg/ppc-warpos/newlib/lib
A=$NL/libcwos.a
O=/mnt/d/tmp/regexfix/out/new
W=/mnt/d/tmp/regexinst
rm -rf $W; mkdir -p $W/stage $W/after $W/m_b $W/m_a
SET="regcomp regexec regfree regerror collate collcmp"

echo "##### 0. before #####"
SZ0=$(stat -c%s $A); N0=$(ppc-morphos-ar t $A | wc -l)
G0=$(ppc-morphos-nm --defined-only $A 2>/dev/null | grep -c ' T ')
printf "  archive %s b, %s members, %s T globals\n" "$SZ0" "$N0" "$G0"
for s in regcomp regexec regfree regerror __collate_range_cmp; do
  printf "  %-22s in the archive now: %s\n" "$s" \
    "$(ppc-morphos-nm --defined-only $A 2>/dev/null | grep -c " T $s\$")"
done

echo
echo "##### 1. backup #####"
cp -p $A $A.pre-regex
printf "  %s.pre-regex %s b  identical: %s\n" "$A" "$(stat -c%s $A.pre-regex)" \
  "$(cmp -s $A $A.pre-regex && echo yes || echo NO)"

echo
echo "##### 2. stage the objects under the archive's naming convention #####"
for f in $SET; do
  [ -f $O/$f.o ] || { echo "  missing $O/$f.o - stopping"; exit 1; }
  cp $O/$f.o $W/stage/lib_a-$f.o
  printf "  lib_a-%-12s %7s b\n" "$f.o" "$(stat -c%s $W/stage/lib_a-$f.o)"
done

echo
echo "##### 3. install #####"
( cd $W/stage && ppc-morphos-ar r $A lib_a-regcomp.o lib_a-regexec.o lib_a-regfree.o \
    lib_a-regerror.o lib_a-collate.o lib_a-collcmp.o ) 2>&1 | sed 's/^/    ar: /'
ppc-morphos-ranlib $A
ppc-morphos-strip --strip-debug $A 2> $W/strip.err
ppc-morphos-ranlib $A
SZ1=$(stat -c%s $A); N1=$(ppc-morphos-ar t $A | wc -l)
G1=$(ppc-morphos-nm --defined-only $A 2>/dev/null | grep -c ' T ')
printf "  archive %s -> %s b   members %s -> %s   T globals %s -> %s\n" \
  "$SZ0" "$SZ1" "$N0" "$N1" "$G0" "$G1"
[ -s $W/strip.err ] && sed 's/^/    strip: /' $W/strip.err
printf "  HA=%s LO=%s  stab sections=%s\n" \
  "$(ppc-morphos-objdump -r $A 2>/dev/null | grep -c ADDR16_HA)" \
  "$(ppc-morphos-objdump -r $A 2>/dev/null | grep -c ADDR16_LO)" \
  "$(ppc-morphos-objdump -h $A 2>/dev/null | grep -c '\.stab')"
[ "$N1" = "$((N0+6))" ] || { echo "  member count did not rise by exactly 6 - stopping"; exit 1; }

echo
echo "##### 4. the five public names must now be in it #####"
for s in regcomp regexec regfree regerror __collate_range_cmp __collate_lookup; do
  printf "  %-22s %s\n" "$s" \
    "$(ppc-morphos-nm --defined-only $A 2>/dev/null | grep -c " T $s\$")"
done

echo
echo "##### 5. each added member vs a --strip-debug copy of its object #####"
bad=0
for f in $SET; do
  ( cd $W/after && ppc-morphos-ar x $A lib_a-$f.o )
  cp $W/stage/lib_a-$f.o $W/s_$f.o
  ppc-morphos-strip --strip-debug $W/s_$f.o
  if cmp -s $W/after/lib_a-$f.o $W/s_$f.o; then v=IDENTICAL; else v=DIFFERS; bad=1; fi
  printf "  lib_a-%-12s member %7s b   stripped object %7s b   %s\n" "$f.o" \
    "$(stat -c%s $W/after/lib_a-$f.o)" "$(stat -c%s $W/s_$f.o)" "$v"
done
[ $bad = 0 ] || { echo "  a member is not what was built - stopping"; exit 1; }

echo
echo "##### 6. NONE of the 611 existing members may have changed #####"
( cd $W/m_b && ppc-morphos-ar x $A.pre-regex )
( cd $W/m_a && ppc-morphos-ar x $A )
d=0
for f in $W/m_b/*.o; do
  m=$(basename $f)
  if [ -f "$W/m_a/$m" ]; then cmp -s "$f" "$W/m_a/$m" || { d=$((d+1)); echo "      CHANGED $m"; }
  else echo "      MISSING $m"; d=$((d+1)); fi
done
printf "  changed or missing: %s of %s   added: %s\n" "$d" \
  "$(ls -1 $W/m_b/*.o | wc -l)" \
  "$(( $(ls -1 $W/m_a/*.o | wc -l) - $(ls -1 $W/m_b/*.o | wc -l) ))"
[ "$d" = 0 ] || { echo "  an existing member changed - stopping"; exit 1; }

echo
echo "INSTALL OK - $SZ1 b, $N1 members.  NOT yet done: the probe."
