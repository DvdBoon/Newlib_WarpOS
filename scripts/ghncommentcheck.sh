#!/bin/sh
# A comment-only change must not alter the object.
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rl-build
K=/mnt/d/tmp/ghnfix
R=/mnt/d/tmp/Newlib_WarpOS-git/libgloss

cd /mnt/d/tmp/libgloss-ll-build || exit 1
cp $K/gethostname.o $K/precomment.o
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable \
  -I. -I$S/libgloss -I$NB/targ-include -I$S/newlib/libc/include \
  -c $R/gethostname.c -o $K/gethostname.o 2>&1 | head -3

if cmp -s $K/precomment.o $K/gethostname.o; then
  echo "  byte-identical to the pre-comment build, as a comment change must be"
else
  echo "  *** CHANGED -- a comment edit altered the object. Investigate. ***"
  exit 1
fi
printf "  the delivered probe is untouched: %s b\n" \
  "$(stat -c%s /mnt/d/Downloads/stacktest.exe)"
printf "  and the staged archive still holds the tested object: %s\n" \
  "$(cmp -s $K/patchlib/libglosswos.a $K/patched.a && echo yes || echo no)"
