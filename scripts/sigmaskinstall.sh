#!/bin/sh
# Install sigprocmask.o into the live libglosswos.a.  This ADDS a member
# (105 -> 106), so the checks differ from a replacement: NONE of the existing
# 105 may change.  INSTALL AND VERIFY ONLY - the relink is a separate step.
export PATH=/gg/bin:$PATH
NL=/gg/ppc-warpos/newlib/lib
A=$NL/libglosswos.a
O=/mnt/d/tmp/sigmaskprobe/sigprocmask.o
W=/mnt/d/tmp/sigmaskinst
rm -rf $W; mkdir -p $W/after $W/m_b $W/m_a

echo "##### 0. state before touching anything #####"
[ -f $A ] || { echo "  no archive at $A"; exit 1; }
[ -f $O ] || { echo "  no object at $O"; exit 1; }
SZ0=$(stat -c%s $A); N0=$(ppc-morphos-ar t $A | wc -l)
G0=$(ppc-morphos-nm --defined-only $A 2>/dev/null | grep -c ' T ')
printf "  archive %s b, %s members, %s T globals\n" "$SZ0" "$N0" "$G0"
printf "  new object %s b (unstripped)\n" "$(stat -c%s $O)"
printf "  sigprocmask in the live archive now: %s   member present: %s\n" \
  "$(ppc-morphos-nm --defined-only $A 2>/dev/null | grep -c ' T sigprocmask$')" \
  "$(ppc-morphos-ar t $A | grep -c '^sigprocmask\.o$')"

echo
echo "##### 1. backup #####"
cp -p $A $A.pre-sigprocmask
printf "  %s.pre-sigprocmask  %s b  identical: %s\n" "$A" \
  "$(stat -c%s $A.pre-sigprocmask)" \
  "$(cmp -s $A $A.pre-sigprocmask && echo yes || echo NO)"

echo
echo "##### 2. install (an ADD, not a replace) #####"
cp $O $W/sigprocmask.o
( cd $W && ppc-morphos-ar r $A sigprocmask.o ) 2>&1 | sed 's/^/    ar: /'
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
[ "$N1" = "$((N0+1))" ] || { echo "  member count did not go up by exactly 1 - stopping"; exit 1; }
[ "$G1" -gt "$G0" ] || { echo "  no new global - stopping"; exit 1; }

echo
echo "##### 3. installed member vs a --strip-debug COPY of the object #####"
( cd $W/after && ppc-morphos-ar x $A sigprocmask.o )
cp $O $W/stripped.o
ppc-morphos-strip --strip-debug $W/stripped.o
printf "  installed member %s b   stripped object %s b\n" \
  "$(stat -c%s $W/after/sigprocmask.o)" "$(stat -c%s $W/stripped.o)"
if cmp -s $W/after/sigprocmask.o $W/stripped.o; then echo "  IDENTICAL"
else echo "  DIFFERS - the install did not land what was built"; exit 1; fi
printf "  it defines: %s   it needs: %s\n" \
  "$(ppc-morphos-nm --defined-only $W/after/sigprocmask.o | awk '{print $2" "$3}' | tr '\n' ' ')" \
  "$(ppc-morphos-nm --undefined-only $W/after/sigprocmask.o | awk '{print $NF}' | tr '\n' ' ')"

echo
echo "##### 4. NONE of the 105 existing members may have changed #####"
( cd $W/m_b && ppc-morphos-ar x $A.pre-sigprocmask )
( cd $W/m_a && ppc-morphos-ar x $A )
d=0
for f in $W/m_b/*.o; do
  m=$(basename $f)
  if [ -f "$W/m_a/$m" ]; then
    cmp -s "$f" "$W/m_a/$m" || { d=$((d+1)); echo "      CHANGED $m"; }
  else echo "      MISSING $m"; d=$((d+1)); fi
done
printf "  changed or missing: %s of %s   added: %s\n" "$d" \
  "$(ls -1 $W/m_b/*.o | wc -l)" \
  "$(( $(ls -1 $W/m_a/*.o | wc -l) - $(ls -1 $W/m_b/*.o | wc -l) ))"
[ "$d" = 0 ] || { echo "  an existing member changed - stopping"; exit 1; }

echo
echo "INSTALL OK - $SZ1 b, $N1 members.  NOT yet done: the relink."
