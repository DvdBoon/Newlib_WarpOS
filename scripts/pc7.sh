#!/bin/sh
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
LB=/mnt/d/tmp/libgloss-ll-build

echo "##### update the source in your tree #####"
cp /mnt/d/tmp/pathconf.c $S/libgloss/warpos/pathconf.c
printf "  %s: %s lines\n" "libgloss/warpos/pathconf.c" "$(wc -l < $S/libgloss/warpos/pathconf.c)"

echo
echo "##### does the object change? (comments only) #####"
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable \
  -I$LB -I$S/libgloss -I/mnt/d/tmp/newlib-rl-build/targ-include -I$S/newlib/libc/include \
  -c $S/libgloss/warpos/pathconf.c -o /tmp/pathconf_new.o > /tmp/pc2.log 2>&1
echo "  compile exit: $?   errors: $(grep -c 'error:' /tmp/pc2.log)"
if cmp -s /tmp/pathconf_new.o $LB/pathconf.o; then
  echo "  object byte-identical to the installed one - no rebuild needed"
else
  printf "  object differs: %s vs %s bytes\n" "$(stat -c%s /tmp/pathconf_new.o)" "$(stat -c%s $LB/pathconf.o)"
fi

echo
echo "##### what the repo actually contains right now #####"
cd /mnt/d/tmp/ppc-warpos-gcc && git ls-files | sed 's/^/  /'
echo "  --- does anything there mention pathconf? ---"
grep -rl "pathconf" . --exclude-dir=.git 2>/dev/null | sed 's/^/    /'
echo "    (nothing listed = not covered)"
