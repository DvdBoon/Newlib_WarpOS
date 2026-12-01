#!/bin/sh
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
B=/mnt/d/tmp/newlib-rel-build

echo "##### is libgloss/warpos wired into the build system? #####"
ls -l $S/libgloss/warpos/Makefile.in 2>&1 | head -2
grep -n "warpos" $S/libgloss/configure.in 2>/dev/null | head -5
echo "--- the old libglosswos Makefile's first lines ---"
head -5 $S/newlib/warpos/libglosswos/Makefile 2>/dev/null

echo
echo "##### fresh build dir #####"
rm -rf $B
mkdir -p $B || exit 1

echo
echo "##### configure, cross, with -mrelocatable added #####"
cd $B || exit 1
$S/newlib/configure \
  --host=ppc-morphos \
  --enable-newlib-mb \
  --enable-newlib-io-c99-formats \
  --disable-shared \
  --disable-multilib \
  --disable-dependency-tracking \
  --enable-newlib-long-time_t \
  CFLAGS='--specs=warpup -O2 -mrelocatable' \
  LDFLAGS='--specs=warpup' \
  CPPFLAGS='--specs=warpup' \
  > $B/configure.out 2>&1
echo "configure exit: $?"
echo "--- last 12 lines ---"
tail -12 $B/configure.out

echo
echo "##### what it decided #####"
grep -nE "result: (powerpc|ppc|x86_64)" $B/config.log 2>/dev/null | head -4
grep -n "^CC=" $B/config.log 2>/dev/null | head -2
grep -n "^CFLAGS=" $B/config.log 2>/dev/null | head -2
