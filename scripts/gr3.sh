#!/bin/sh
export PATH=/gg/bin:$PATH
O=/mnt/d/tmp/gthrfix
INC="-I$O -I/gg/os-include -I/gg/ppc-warpos/newlib/include"

# the .c includes "gthr-morphos.h" from its own directory, so both variants
# need their matching header next to them
mkdir -p $O/before $O/after
cp $O/gthr-morphos.c.before $O/before/gthr-morphos.c
cp $O/gthr-morphos.h.before $O/before/gthr-morphos.h
cp $O/gthr-morphos.c        $O/after/gthr-morphos.c
cp $O/gthr-morphos.h        $O/after/gthr-morphos.h

for v in before after; do
  echo "##### syntax check: $v #####"
  ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -fsyntax-only \
    -I$O/$v -I/gg/os-include -I/gg/ppc-warpos/newlib/include \
    $O/$v/gthr-morphos.c > $O/$v.log 2>&1
  echo "  exit: $?   errors: $(grep -c 'error:' $O/$v.log)   warnings: $(grep -c 'warning:' $O/$v.log)"
  grep -E "error:|warning:" $O/$v.log | head -12 | sed 's/^/    /'
done

echo
echo "##### errors the patch INTRODUCED (after minus before) #####"
grep "error:" $O/before.log 2>/dev/null | sed "s|$O/before/||" | sort > /tmp/b.err
grep "error:" $O/after.log  2>/dev/null | sed "s|$O/after/||"  | sort > /tmp/a.err
comm -13 /tmp/b.err /tmp/a.err | sed 's/^/    /'
echo "  (nothing listed = the patch added no new errors)"
