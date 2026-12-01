#!/bin/sh
# Compile from the ORIGINAL source path instead of the repo path, same recipe.
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rl-build
B=/mnt/d/tmp/libgloss-ll-build
W=/mnt/d/tmp/lgverify
INC="-I. -I$S/libgloss -I$NB/targ-include -I$S/newlib/libc/include"
mkdir -p $W/src
for b in dirname popen times execvp __stdiowin getpass getpwnam; do
  ( cd $B && ppc-morphos-gcc --specs=warpup -O2 -mrelocatable $INC -c $S/libgloss/warpos/$b.c -o $W/src/$b.o ) 2>/dev/null
  cp $W/src/$b.o $W/src/s_$b.o && ppc-morphos-strip --strip-debug $W/src/s_$b.o
  printf "  %-14s built from source path: %s b   vs installed member %s b   %s\n" "$b.o" \
    "$(stat -c%s $W/src/s_$b.o 2>/dev/null || echo FAIL)" \
    "$(stat -c%s $W/mem/$b.o 2>/dev/null)" \
    "$(cmp -s $W/src/s_$b.o $W/mem/$b.o && echo 'BYTE-IDENTICAL' || echo differs)"
done
echo
echo "  and the serial, from the source path vs installed:"
for b in dirname popen times; do
  printf "    %-10s mine(src path) %s   installed %s\n" "$b.o" \
    "$(ppc-morphos-nm --defined-only $W/src/s_$b.o 2>/dev/null | awk '$2=="b"{print $3}' | head -1)" \
    "$(ppc-morphos-nm --defined-only $W/mem/$b.o 2>/dev/null | awk '$2=="b"{print $3}' | head -1)"
done
