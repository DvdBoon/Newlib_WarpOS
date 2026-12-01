#!/bin/sh
export PATH=/gg/bin:$PATH
O=/mnt/d/tmp/gthrfix
R=/mnt/d/tmp/gthrcmp/gcc9/gcc-9.2.0/libgcc/config/rs6000

cp $R/gthr-amigaos-asserts.h $O/before/
cp $R/gthr-amigaos-asserts.h $O/after/

for v in before after; do
  echo "##### syntax check: $v #####"
  ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -fsyntax-only \
    -I$O/$v -I/gg/os-include -I/gg/ppc-warpos/newlib/include \
    $O/$v/gthr-morphos.c > $O/$v.log 2>&1
  echo "  exit: $?   errors: $(grep -c 'error:' $O/$v.log)   warnings: $(grep -c 'warning:' $O/$v.log)"
  grep -E "error:|warning:" $O/$v.log | head -14 | sed 's/^/    /'
done

echo
echo "##### errors the patch INTRODUCED (after minus before) #####"
grep "error:" $O/before.log 2>/dev/null | sed "s|.*/gthr-morphos.c|gthr-morphos.c|" | sort > /tmp/b.err
grep "error:" $O/after.log  2>/dev/null | sed "s|.*/gthr-morphos.c|gthr-morphos.c|" | sort > /tmp/a.err
comm -13 /tmp/b.err /tmp/a.err | sed 's/^/    /'
echo "  (nothing listed above = no new errors from the patch)"
