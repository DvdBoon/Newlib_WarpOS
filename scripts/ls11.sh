#!/bin/sh
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/gcc9src/sdk-source/gcc9/gcc-9.2.0
B=/mnt/d/tmp/libstdcxx-spec-build
INST=/gg/ppc-warpos/newlib/include/c++/bits/c++config.h
NL=/gg/ppc-warpos/newlib/lib
L=/gg/ppc-warpos/lib
W=/mnt/d/tmp/specbuild
mkdir -p $W

echo "##### 1. configure with NO -mrelocatable in CFLAGS/CXXFLAGS #####"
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
  CFLAGS='-O2' \
  CXXFLAGS='-O2' \
  CPPFLAGS='--specs=warpup' \
  LDFLAGS='--specs=warpup' > $B/conf.log 2>&1
echo "  configure exit: $?"

echo
echo "##### 2. did the link tests stop failing? #####"
printf "  'failed to merge target specific data' : %s   (was 73)\n" \
  "$(grep -c 'failed to merge target specific data' $B/config.log 2>/dev/null)"
printf "  'checking for sin in -lm'              : %s   (was 0)\n" \
  "$(grep -c 'checking for sin in -lm' $B/config.log 2>/dev/null)"
printf "  glibcxx_cv_func_* = yes                : %s   (was 0)\n" \
  "$(grep -coE 'glibcxx_cv_func_[a-z0-9_]+=yes' $B/config.log 2>/dev/null)"
printf "  glibcxx_cv_func_* = no                 : %s   (was 0)\n" \
  "$(grep -coE 'glibcxx_cv_func_[a-z0-9_]+=no' $B/config.log 2>/dev/null)"
printf "  ac_cv_func_* = yes                     : %s   (was 0)\n" \
  "$(grep -c '^ac_cv_func_.*=yes' $B/config.log 2>/dev/null)"

echo
echo "##### 3. the generated header vs the installed 2019 one #####"
NEW=$(find $B -name c++config.h 2>/dev/null | head -1)
printf "  new header: %s\n" "$NEW"
grep -o '^#define _GLIBCXX_[A-Z0-9_]*' "$INST" | sort -u > $W/inst.txt
grep -o '^#define _GLIBCXX_[A-Z0-9_]*' "$NEW"  | sort -u > $W/new.txt
printf "  installed defines: %s   new defines: %s\n" "$(wc -l < $W/inst.txt)" "$(wc -l < $W/new.txt)"
printf "  HAS_GTHREADS in the new header: %s\n" "$(grep -c '^#define _GLIBCXX_HAS_GTHREADS' $NEW)"
printf "  in installed but still missing from new: %s\n" "$(comm -23 $W/inst.txt $W/new.txt | wc -l)"
comm -23 $W/inst.txt $W/new.txt | sed 's/#define /    missing: /'
printf "  in new but not installed: %s\n" "$(comm -13 $W/inst.txt $W/new.txt | wc -l)"
comm -13 $W/inst.txt $W/new.txt | sed 's/#define /    extra:   /'

echo
echo "##### 4. make #####"
make -k -j"$(nproc)" > $B/make.log 2>&1
echo "  make exit: $?   Error lines: $(grep -c 'Error [0-9]' $B/make.log)"
grep -E "fatal error|error:" $B/make.log | sort -u | head -6 | sed 's/^/    /'
for a in $B/src/.libs/libstdc++.a $B/libsupc++/.libs/libsupc++.a; do
  [ -f "$a" ] && printf "  %-20s %8s bytes  HA=%s LO=%s\n" "$(basename $a)" "$(stat -c%s $a)" \
    "$(ppc-morphos-readelf -r $a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
    "$(ppc-morphos-readelf -r $a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
done

echo
echo "##### 5. is the ioctl fix still in it? #####"
A=$B/src/.libs/libstdc++.a
printf "  basic_file.o reference: %s\n" \
  "$(ppc-morphos-nm -A $A 2>/dev/null | grep -wE 'U ioctl|U _?Z5ioctlimz' | sed 's/.*lib//')"
