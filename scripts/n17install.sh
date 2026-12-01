#!/bin/sh
# Install the N17 fix (two scoped DeleteVar calls in _unsetenv_r) into the
# live libcwos.a.  INSTALL AND VERIFY ONLY - nothing is linked here.  The
# relink check runs as a separate step, after this output has been read.
export PATH=/gg/bin:$PATH
NL=/gg/ppc-warpos/newlib/lib
A=$NL/libcwos.a
O=/mnt/d/tmp/gvar2fix/lib_a-setenv_r.o
W=/mnt/d/tmp/n17inst
rm -rf $W; mkdir -p $W/before $W/after $W/m_b $W/m_a

echo "##### 0. state before touching anything #####"
[ -f $A ] || { echo "  no archive at $A - stopping"; exit 1; }
[ -f $O ] || { echo "  no object at $O - stopping"; exit 1; }
SZ0=$(stat -c%s $A); N0=$(ppc-morphos-ar t $A | wc -l)
printf "  archive     %s b, %s members\n" "$SZ0" "$N0"
printf "  new object  %s b (unstripped)\n" "$(stat -c%s $O)"
( cd $W/before && ppc-morphos-ar x $A lib_a-setenv_r.o )
printf "  member currently installed: %s b\n" "$(stat -c%s $W/before/lib_a-setenv_r.o)"

echo
echo "##### 1. backup first #####"
cp -p $A $A.pre-n17
printf "  %s.pre-n17  %s b  identical: %s\n" "$A" "$(stat -c%s $A.pre-n17)" \
  "$(cmp -s $A $A.pre-n17 && echo yes || echo NO)"

echo
echo "##### 2. install #####"
cp $O $W/lib_a-setenv_r.o
( cd $W && ppc-morphos-ar r $A lib_a-setenv_r.o ) 2>&1 | sed 's/^/    ar: /'
ppc-morphos-ranlib $A
ppc-morphos-strip --strip-debug $A 2> $W/strip.err
ppc-morphos-ranlib $A
SZ1=$(stat -c%s $A); N1=$(ppc-morphos-ar t $A | wc -l)
printf "  archive %s b -> %s b   members %s -> %s\n" "$SZ0" "$SZ1" "$N0" "$N1"
[ -s $W/strip.err ] && sed 's/^/    strip: /' $W/strip.err
[ "$N0" = "$N1" ] || { echo "  MEMBER COUNT CHANGED - stopping"; exit 1; }

echo
echo "##### 3. installed member vs a --strip-debug COPY of the object #####"
echo "       (never against the raw object: that difference is a symbol table)"
( cd $W/after && ppc-morphos-ar x $A lib_a-setenv_r.o )
cp $O $W/stripped.o
ppc-morphos-strip --strip-debug $W/stripped.o
printf "  installed member %s b   stripped object %s b\n" \
  "$(stat -c%s $W/after/lib_a-setenv_r.o)" "$(stat -c%s $W/stripped.o)"
if cmp -s $W/after/lib_a-setenv_r.o $W/stripped.o; then
  echo "  IDENTICAL - the archive holds exactly the object that was built"
else
  echo "  DIFFERS - the install did not land what was built"
  cmp $W/after/lib_a-setenv_r.o $W/stripped.o 2>&1 | head -3 | sed 's/^/    /'
  exit 1
fi

echo
echo "##### 4. the fix must be visible in the INSTALLED member #####"
echo "       flag constants, whose VALUE changed: 512 = LV_VAR|GVF_LOCAL_ONLY,"
echo "       256 = LV_VAR|GVF_GLOBAL_ONLY.  An LVO count cannot see this at -O2."
for tag in before after; do
  printf "    %-7s %s\n" "$tag" \
    "$(ppc-morphos-objdump -d $W/$tag/lib_a-setenv_r.o 2>/dev/null \
       | grep -oE 'li +r[0-9]+,-?[0-9]+' | grep -oE '\-?[0-9]+$' \
       | sort -n | uniq -c | tr -s ' ' | paste -sd' ' -)"
done
bad=0
for pair in "512:GVF_LOCAL_ONLY" "256:GVF_GLOBAL_ONLY"; do
  val=${pair%%:*}; nm=${pair##*:}
  b=$(ppc-morphos-objdump -d $W/before/lib_a-setenv_r.o 2>/dev/null | grep -cE ",$val\$")
  a=$(ppc-morphos-objdump -d $W/after/lib_a-setenv_r.o  2>/dev/null | grep -cE ",$val\$")
  printf "  %-18s (%s): before %s  after %s" "$nm" "$val" "$b" "$a"
  if [ "$a" -ge 1 ] && [ "$b" = 0 ]; then echo "   OK"; else echo "   MISMATCH"; bad=1; fi
done
[ $bad = 0 ] || { echo "  the installed member does not carry the fix"; exit 1; }

echo
echo "##### 5. exactly ONE member may differ from the backup #####"
( cd $W/m_b && ppc-morphos-ar x $A.pre-n17 )
( cd $W/m_a && ppc-morphos-ar x $A )
d=0; : > $W/which.txt
for f in $W/m_b/*.o; do
  m=$(basename $f)
  if [ -f "$W/m_a/$m" ]; then
    cmp -s "$f" "$W/m_a/$m" || { d=$((d+1)); echo "$m" >> $W/which.txt; }
  else
    echo "MISSING $m" >> $W/which.txt; d=$((d+1))
  fi
done
printf "  differing: %s of %s\n" "$d" "$(ls -1 $W/m_b/*.o | wc -l)"
sed 's/^/      /' $W/which.txt
[ "$d" = 1 ] || { echo "  more than the intended member changed"; exit 1; }

echo
echo "INSTALL OK - archive $SZ1 b, one member replaced, fix visible in it."
echo "NOT yet done: the relink check from this installed archive."
