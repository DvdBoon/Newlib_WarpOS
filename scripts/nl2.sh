#!/bin/sh
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rl-build
LB=/mnt/d/tmp/libgloss-ll-build
I=$S/newlib/libc/include
INC="-I. -I$S/libgloss -I$NB/targ-include -I$I"

cd $LB || exit 1
echo "##### which libgloss files failed, and why #####"
N=0
for o in $(cat $LB/objs2.txt); do
  c=$(echo "$o" | sed 's/\.o$/.c/'); src=$S/libgloss/warpos/$c
  [ -f "$src" ] || continue
  [ -f "$LB/$o" ] && continue
  N=$((N+1))
  if [ $N -le 3 ]; then
    echo "--- $c ---"
    ppc-morphos-gcc --specs=warpup -O2 -mrelocatable $INC -c "$src" -o /tmp/x.o 2>&1 | head -8 | sed 's/^/    /'
  fi
done
echo "  total missing objects: $N"

echo
echo "##### does the new targ-include differ from the old one? #####"
diff -rq /mnt/d/tmp/newlib-rel-build/targ-include $NB/targ-include 2>&1 | head -10 | sed 's/^/  /'
echo "  --- file counts ---"
printf "  old: %s   new: %s\n" \
  "$(find /mnt/d/tmp/newlib-rel-build/targ-include -type f | wc -l)" \
  "$(find $NB/targ-include -type f | wc -l)"
