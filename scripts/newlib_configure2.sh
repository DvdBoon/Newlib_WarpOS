#!/bin/sh
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
B=/mnt/d/tmp/newlib-rel-build

rm -rf $B
mkdir -p $B || exit 1
cd $B || exit 1

echo "##### configure with the compiler named explicitly #####"
$S/newlib/configure \
  --host=ppc-morphos \
  --enable-newlib-mb \
  --enable-newlib-io-c99-formats \
  --disable-shared \
  --disable-multilib \
  --disable-dependency-tracking \
  --enable-newlib-long-time_t \
  CC=ppc-morphos-gcc \
  CFLAGS='--specs=warpup -O2 -mrelocatable' \
  LDFLAGS='--specs=warpup' \
  CPPFLAGS='--specs=warpup' \
  > $B/configure.out 2>&1
echo "configure exit: $?"
tail -8 $B/configure.out

echo
echo "##### what the Makefile will now invoke #####"
grep -nE "^CC *=|^CCAS *=|^CFLAGS *=|^AR *=|^RANLIB *=" $B/Makefile 2>/dev/null | head

echo
echo "##### prove it is the right compiler #####"
grep -nE "^configure:[0-9]+: ppc-morphos-gcc " $B/config.log 2>/dev/null | head -3
PATH=/gg/bin:$PATH ppc-morphos-gcc -dumpmachine
