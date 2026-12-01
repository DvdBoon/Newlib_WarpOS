#!/bin/sh
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/gcc9src/sdk-source/gcc9/gcc-9.2.0
B=/mnt/d/tmp/libstdcxx-rel-build

rm -rf $B; mkdir -p $B
cd $B || exit 1

echo "##### configure with --with-newlib #####"
$S/libstdc++-v3/configure \
  --host=ppc-morphos \
  --with-newlib \
  --disable-multilib --disable-shared \
  --enable-threads=posix \
  --enable-version-specific-runtime-libs \
  --disable-libstdcxx-pch \
  --with-target-subdir=ppc-morphos \
  --prefix=/gg --with-sysroot=/gg \
  CC='ppc-morphos-gcc --specs=warpup' \
  CXX='ppc-morphos-g++ --specs=warpup' \
  CFLAGS='-O2 -mrelocatable' \
  CXXFLAGS='-O2 -mrelocatable' \
  CPPFLAGS='--specs=warpup' \
  LDFLAGS='--specs=warpup' \
  > $B/conf.log 2>&1
echo "  configure exit: $?"
tail -6 $B/conf.log | sed 's/^/    /'

echo
echo "##### Makefile produced? #####"
ls -l $B/Makefile 2>/dev/null | sed 's/^/  /'

echo
echo "##### the generated gthr-default.h #####"
for f in $(find $B -name 'gthr-default.h' 2>/dev/null); do
  printf "  %s\n    %s lines, __gthr_morphos_ hits=%s, __gthread_ hits=%s\n" "$f" \
    "$(wc -l < $f)" "$(grep -c '__gthr_morphos_' $f)" "$(grep -c '__gthread_' $f)"
done
