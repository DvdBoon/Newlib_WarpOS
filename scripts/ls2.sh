#!/bin/sh
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/gcc9src/sdk-source/gcc9/gcc-9.2.0
B=/mnt/d/tmp/libstdcxx-rel-build

mkdir -p $B
cd $B || exit 1

echo "##### configure libstdc++-v3 the same way, plus -mrelocatable #####"
$S/libstdc++-v3/configure \
  --host=ppc-morphos \
  --disable-multilib --disable-shared \
  --enable-threads=posix \
  --enable-version-specific-runtime-libs \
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
tail -8 $B/conf.log | sed 's/^/    /'

echo
echo "##### did it produce a Makefile? #####"
ls -l $B/Makefile 2>/dev/null | sed 's/^/  /'

echo
echo "##### which gthr-default.h did it generate? #####"
find $B -name 'gthr-default.h' 2>/dev/null | sed 's/^/  /'
for f in $(find $B -name 'gthr-default.h' 2>/dev/null); do
  printf "    %s lines, __gthr_morphos_ hits=%s, __gthread_ hits=%s\n" \
    "$(wc -l < $f)" "$(grep -c '__gthr_morphos_' $f)" "$(grep -c '__gthread_' $f)"
done
