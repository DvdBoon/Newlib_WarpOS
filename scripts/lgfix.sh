#!/bin/sh
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/gcc9src/sdk-source/gcc9
T=$S/gcc-9.2.0
L=$T/libgcc
B=/mnt/d/tmp/libgcc-rel-build

echo "##### finish the extraction (no delete: tar overwrites in place) #####"
cd $S && tar -xf gcc-9.2.0.tar.xz
echo "  tar exit: $?   files on disk now: $(find $T -type f | wc -l)"

echo
echo "##### apply the morphos patch #####"
cd $T && patch -p1 -s --forward < ../gcc-9-morphos.diff > /tmp/patch.log 2>&1
echo "  patch exit: $?"
tail -4 /tmp/patch.log | sed 's/^/    /'
touch $T/.sources-stamp

echo
echo "##### configure libgcc, same recipe as newlib #####"
mkdir -p $B; cd $B || exit 1
$L/configure --host=ppc-morphos \
  CC=ppc-morphos-gcc \
  CFLAGS='--specs=warpup -O2 -mrelocatable' \
  LDFLAGS='--specs=warpup' CPPFLAGS='--specs=warpup' > $B/conf.log 2>&1
echo "  configure exit: $?"
tail -8 $B/conf.log | sed 's/^/    /'
