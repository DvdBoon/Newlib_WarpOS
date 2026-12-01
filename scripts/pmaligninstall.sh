#!/bin/sh
# Install mallocglue.o (posix_memalign) into the live libglosswos.a.
# INSTALL AND VERIFY ONLY - the relink from the installed archive is a separate
# step, run after this output has been read.
export PATH=/gg/bin:$PATH
NL=/gg/ppc-warpos/newlib/lib
A=$NL/libglosswos.a
O=/mnt/d/tmp/pmalignprobe/mallocglue.o
W=/mnt/d/tmp/pmaligninst
rm -rf $W; mkdir -p $W/before $W/after $W/m_b $W/m_a

echo "##### 0. state before touching anything #####"
[ -f $A ] || { echo "  no archive at $A"; exit 1; }
[ -f $O ] || { echo "  no object at $O"; exit 1; }
SZ0=$(stat -c%s $A); N0=$(ppc-morphos-ar t $A | wc -l)
G0=$(ppc-morphos-nm --defined-only $A 2>/dev/null | grep -c ' T ')
printf "  archive %s b, %s members, %s T globals\n" "$SZ0" "$N0" "$G0"
printf "  new object %s b (unstripped)\n" "$(stat -c%s $O)"
( cd $W/before && ppc-morphos-ar x $A mallocglue.o )
printf "  member currently installed: %s b\n" "$(stat -c%s $W/before/mallocglue.o)"
printf "  posix_memalign in the live archive now: %s\n" \
  "$(ppc-morphos-nm --defined-only $A 2>/dev/null | grep -c ' T posix_memalign$')"

echo
echo "##### 1. backup #####"
cp -p $A $A.pre-posix_memalign
printf "  %s.pre-posix_memalign  %s b  identical: %s\n" "$A" \
  "$(stat -c%s $A.pre-posix_memalign)" \
  "$(cmp -s $A $A.pre-posix_memalign && echo yes || echo NO)"

echo
echo "##### 2. install #####"
cp $O $W/mallocglue.o
( cd $W && ppc-morphos-ar r $A mallocglue.o ) 2>&1 | sed 's/^/    ar: /'
ppc-morphos-ranlib $A
ppc-morphos-strip --strip-debug $A 2> $W/strip.err
ppc-morphos-ranlib $A
SZ1=$(stat -c%s $A); N1=$(ppc-morphos-ar t $A | wc -l)
G1=$(ppc-morphos-nm --defined-only $A 2>/dev/null | grep -c ' T ')
printf "  archive %s -> %s b   members %s -> %s   T globals %s -> %s\n" \
  "$SZ0" "$SZ1" "$N0" "$N1" "$G0" "$G1"
[ -s $W/strip.err ] && sed 's/^/    strip: /' $W/strip.err
printf "  debug bytes left: HA=%s LO=%s  stab sections=%s\n" \
  "$(ppc-morphos-objdump -r $A 2>/dev/null | grep -c ADDR16_HA)" \
  "$(ppc-morphos-objdump -r $A 2>/dev/null | grep -c ADDR16_LO)" \
  "$(ppc-morphos-objdump -h $A 2>/dev/null | grep -c '\.stab')"
[ "$N0" = "$N1" ] || { echo "  MEMBER COUNT CHANGED - stopping"; exit 1; }
[ "$G1" -ge "$G0" ] || { echo "  GLOBALS LOST - stopping"; exit 1; }

echo
echo "##### 3. installed member vs a --strip-debug COPY of the object #####"
( cd $W/after && ppc-morphos-ar x $A mallocglue.o )
cp $O $W/stripped.o
ppc-morphos-strip --strip-debug $W/stripped.o
printf "  installed member %s b   stripped object %s b\n" \
  "$(stat -c%s $W/after/mallocglue.o)" "$(stat -c%s $W/stripped.o)"
if cmp -s $W/after/mallocglue.o $W/stripped.o; then
  echo "  IDENTICAL"
else
  echo "  DIFFERS - the install did not land what was built"
  exit 1
fi

echo
echo "##### 4. posix_memalign must now be in the live archive #####"
printf "  T posix_memalign: %s\n" \
  "$(ppc-morphos-nm --defined-only $A 2>/dev/null | grep -c ' T posix_memalign$')"
printf "  the member still defines: %s\n" \
  "$(ppc-morphos-nm --defined-only $W/after/mallocglue.o | awk '{print $3}' | sort | tr '\n' ' ')"

echo
echo "##### 5. exactly ONE member may differ from the backup #####"
( cd $W/m_b && ppc-morphos-ar x $A.pre-posix_memalign )
( cd $W/m_a && ppc-morphos-ar x $A )
d=0; : > $W/which.txt
for f in $W/m_b/*.o; do
  m=$(basename $f)
  if [ -f "$W/m_a/$m" ]; then
    cmp -s "$f" "$W/m_a/$m" || { d=$((d+1)); echo "$m" >> $W/which.txt; }
  else echo "MISSING $m" >> $W/which.txt; d=$((d+1)); fi
done
printf "  differing: %s of %s\n" "$d" "$(ls -1 $W/m_b/*.o | wc -l)"
sed 's/^/      /' $W/which.txt
[ "$d" = 1 ] || { echo "  more than the intended member changed"; exit 1; }

echo
echo "INSTALL OK - $SZ1 b.  NOT yet done: the relink from this archive."
