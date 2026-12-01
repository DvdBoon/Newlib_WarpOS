#!/bin/sh
# Step 2: is the installed archive COHERENT about the FILE layout?
#
# a992b95 removed a WARPUP arm that made _file an int instead of the stock
# short. That moves every field after it, including the six the port appends
# (_handle, _amode, _fdflags, _open_flags, _fcntl, _nestcnt). Any object built
# against the older header disagrees with the rest about where those live, and
# nothing in either layer would look wrong on its own.
#
# Test: rebuild every libgloss source against the CURRENT header and compare
# each object with the installed member. A member that differs was built from
# different source or a different header. Files changed today are expected to
# match, because they were installed from these same builds.
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rl-build
B=/mnt/d/tmp/libgloss-ll-build
R=/mnt/d/tmp/Newlib_WarpOS-git/libgloss
NL=/gg/ppc-warpos/newlib/lib
K=/mnt/d/tmp/stdiofix
rm -rf $K; mkdir -p $K/new $K/inst
cd $B || exit 1
INC="-I. -I$S/libgloss -I$NB/targ-include -I$S/newlib/libc/include"

echo "=== expected offsets from the CURRENT header ==="
cat > $K/off.c <<'EOF'
#include <stdio.h>
#include <stddef.h>
volatile int o_file     = (int)offsetof(FILE, _file)     + 100000;
volatile int o_handle   = (int)offsetof(FILE, _handle)   + 200000;
volatile int o_fdflags  = (int)offsetof(FILE, _fdflags)  + 300000;
volatile int o_nestcnt  = (int)offsetof(FILE, _nestcnt)  + 400000;
volatile int sz_file    = (int)sizeof(FILE)              + 500000;
EOF
ppc-morphos-gcc --specs=warpup -O2 $INC -S $K/off.c -o $K/off.s 2>&1 | head -4
for n in o_file o_handle o_fdflags o_nestcnt sz_file; do
  v=$(awk -v s="$n" '$0 ~ "^"s":" {f=1; next} f && /\.long/ {print $2; exit}' $K/off.s)
  base=$(echo $n | sed 's/.*//')
  printf "  %-10s raw %-8s\n" "$n" "$v"
done
echo "  (subtract 100000/200000/300000/400000/500000 respectively)"

echo
echo "=== rebuild all sources and compare with the installed members ==="
( cd $K/inst && ppc-morphos-ar x $NL/libglosswos.a )
same=0; diff=0; noobj=0; nomember=0
difflist=""
for c in $R/*.c; do
  b=$(basename $c .c)
  ppc-morphos-gcc --specs=warpup -O2 -mrelocatable $INC -c "$c" \
    -o "$K/new/$b.o" > /dev/null 2>&1
  if [ ! -f "$K/new/$b.o" ]; then
    noobj=$((noobj+1)); continue
  fi
  if [ ! -f "$K/inst/$b.o" ]; then
    nomember=$((nomember+1)); continue
  fi
  ppc-morphos-strip --strip-debug "$K/new/$b.o" 2>/dev/null
  if cmp -s "$K/new/$b.o" "$K/inst/$b.o"; then
    same=$((same+1))
  else
    diff=$((diff+1)); difflist="$difflist $b"
  fi
done
printf "  identical to the installed member: %s\n" "$same"
printf "  DIFFERENT:                         %s ->%s\n" "$diff" "$difflist"
printf "  would not compile:                 %s\n" "$noobj"
printf "  in the repo but not in the archive: %s\n" "$nomember"
echo
echo "  (A difference means the installed object was built from other source"
echo "   or another header. Today's seven commits were installed from these"
echo "   same builds, so they should be among the identical ones.)"
