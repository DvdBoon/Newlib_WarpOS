#!/bin/sh
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/gcc9src/sdk-source/gcc9/gcc-9.2.0
B=/mnt/d/tmp/libstdcxx-externc-build

echo "##### configure: same as ls8.sh but WITHOUT -D_GLIBCXX_NO_IOCTL #####"
rm -rf $B; mkdir -p $B; cd $B || exit 1
$S/libstdc++-v3/configure \
  --host=ppc-morphos --with-newlib \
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
  LDFLAGS='--specs=warpup' > $B/conf.log 2>&1
echo "  configure exit: $?"
ls -l $B/Makefile 2>/dev/null | sed 's/^/  /'

echo
echo "##### make #####"
make -k -j"$(nproc)" > $B/make.log 2>&1
echo "  make exit: $?   Error lines: $(grep -c 'Error [0-9]' $B/make.log)"
grep -E "fatal error|error:" $B/make.log | sort -u | head -6 | sed 's/^/    /'

echo
echo "##### result #####"
for a in $B/src/.libs/libstdc++.a $B/libsupc++/.libs/libsupc++.a; do
  [ -f "$a" ] && printf "  %-64s %8s bytes  HA=%s LO=%s\n" "$a" "$(stat -c%s $a)" \
    "$(ppc-morphos-readelf -r $a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
    "$(ppc-morphos-readelf -r $a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
done

echo
echo "##### the symbol in showmanyc's object #####"
A=$B/src/.libs/libstdc++.a
printf "  mangled _Z5ioctlimz: %s\n" "$(ppc-morphos-nm $A 2>/dev/null | grep -cE '[UwW] _?Z5ioctlimz')"
printf "  plain ioctl:         %s\n" "$(ppc-morphos-nm $A 2>/dev/null | grep -cwE 'U ioctl')"
ppc-morphos-nm -A $A 2>/dev/null | grep -wE "U ioctl|U _?Z5ioctlimz" | sed 's/^/    /'
