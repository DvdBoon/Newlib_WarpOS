#!/bin/sh
# Which source would not compile, and which is in the repo but not the archive?
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rl-build
B=/mnt/d/tmp/libgloss-ll-build
R=/mnt/d/tmp/Newlib_WarpOS-git/libgloss
NL=/gg/ppc-warpos/newlib/lib
K=/mnt/d/tmp/stdiofix
cd $B || exit 1
INC="-I. -I$S/libgloss -I$NB/targ-include -I$S/newlib/libc/include"

echo "=== sources that will not compile ==="
for c in $R/*.c; do
  b=$(basename $c .c)
  if [ ! -f "$K/new/$b.o" ]; then
    echo "  --- $b.c ---"
    ppc-morphos-gcc --specs=warpup -O2 -mrelocatable $INC -c "$c" -o /tmp/x.o 2>&1 \
      | head -6 | sed 's/^/      /'
  fi
done

echo
echo "=== in the repo but not in the archive ==="
for c in $R/*.c; do
  b=$(basename $c .c)
  [ -f "$K/inst/$b.o" ] || echo "  $b.c"
done

echo
echo "=== in the archive but not in the repo ==="
for o in $K/inst/*.o; do
  b=$(basename $o .o)
  [ -f "$R/$b.c" ] || echo "  $b.o"
done
