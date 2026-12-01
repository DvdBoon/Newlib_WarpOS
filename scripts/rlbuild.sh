#!/bin/sh
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
K=/mnt/d/tmp/newlib-rl-build

if [ -e "$K" ]; then echo "STOP: $K already exists, not touching it"; exit 1; fi
mkdir -p "$K" || exit 1
cd "$K" || exit 1

echo "##### configure: the 29 Nov line plus --enable-newlib-retargetable-locking #####"
$S/newlib/configure --host=ppc-morphos \
  --enable-newlib-mb \
  --enable-newlib-io-c99-formats \
  --enable-newlib-io-long-long \
  --enable-newlib-retargetable-locking \
  --disable-shared \
  --disable-multilib \
  --disable-dependency-tracking \
  --enable-newlib-long-time_t \
  CC=ppc-morphos-gcc \
  CFLAGS='--specs=warpup -O2 -mrelocatable -DMALLOC_PROVIDED' \
  LDFLAGS=--specs=warpup \
  CPPFLAGS=--specs=warpup \
  libc_cv_initfinit_array=no > configure.log 2>&1
echo "  configure exit $?"
echo "  newlib.h switch lines:"
grep -n "_RETARGETABLE_LOCKING\|_WANT_IO_LONG_LONG" newlib.h | sed 's/^/    /'
echo "  lock.c in libc/misc/Makefile:"
grep -n "lib_a-lock" libc/misc/Makefile 2>/dev/null | head -4 | sed 's/^/    /'

echo
echo "##### make #####"
make > make.log 2>&1
echo "  make exit $?"
echo "  Error lines: $(grep -c 'Error' make.log)"
grep -m6 "Error" make.log | sed 's/^/    /'
ls -l libc.a 2>/dev/null | sed 's/^/  /'
echo "  members: $(ppc-morphos-ar t libc.a 2>/dev/null | wc -l)   (29 Nov tree has 611)"
echo "  lock-named members:"
ppc-morphos-ar t libc.a 2>/dev/null | grep -i lock | sed 's/^/    /'
echo
echo "  HA=$(ppc-morphos-readelf -r libc.a 2>/dev/null | grep -c R_PPC_ADDR16_HA) LO=$(ppc-morphos-readelf -r libc.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
echo "DONE"
