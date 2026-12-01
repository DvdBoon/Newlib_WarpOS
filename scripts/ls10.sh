#!/bin/sh
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/gcc9src/sdk-source/gcc9/gcc-9.2.0
B=/mnt/d/tmp/libstdcxx-fsts-build
OLD=/gg/ppc-warpos/newlib/include/c++/bits/c++config.h
NL=/gg/ppc-warpos/newlib/lib
L=/gg/ppc-warpos/lib
W=/mnt/d/tmp/fstschk
mkdir -p $W

echo "##### 1. configure, adding --enable-libstdcxx-filesystem-ts=yes #####"
rm -rf $B; mkdir -p $B; cd $B || exit 1
$S/libstdc++-v3/configure \
  --host=ppc-morphos --with-newlib \
  --disable-multilib --disable-shared \
  --enable-threads=posix \
  --enable-version-specific-runtime-libs \
  --disable-libstdcxx-pch \
  --enable-libstdcxx-filesystem-ts=yes \
  --with-target-subdir=ppc-morphos \
  --prefix=/gg --with-sysroot=/gg \
  CC='ppc-morphos-gcc --specs=warpup' \
  CXX='ppc-morphos-g++ --specs=warpup' \
  CFLAGS='-O2 -mrelocatable' \
  CXXFLAGS='-O2 -mrelocatable' \
  CPPFLAGS='--specs=warpup' \
  LDFLAGS='--specs=warpup' > $B/conf.log 2>&1
echo "  configure exit: $?"

echo
echo "##### 2. did the probes run this time, and which branch? #####"
printf "  gcc_no_link lines:      %s\n" "$(grep -c 'gcc_no_link' $B/config.log 2>/dev/null)"
grep -n "gcc_no_link=" $B/config.log 2>/dev/null | head -3 | sed 's/^/    /'
printf "  'Link tests are not allowed': %s\n" "$(grep -c 'Link tests are not allowed' $B/config.log 2>/dev/null)"
echo "  --- the filesystem probe results ---"
grep -E "^glibcxx_cv_(readlink|link|symlink|truncate|realpath|dirent_d_type|utimensat|fchmod|fchmodat|sendfile|statvfs)=" $B/config.log 2>/dev/null | sort | sed 's/^/    /'
printf "  whether to build Filesystem TS: %s\n" \
  "$(grep -A1 'whether to build Filesystem TS' $B/config.log 2>/dev/null | grep -m1 'result:' | sed 's/.*result: //')"

echo
echo "##### 3. make #####"
make -k -j"$(nproc)" > $B/make.log 2>&1
echo "  make exit: $?   Error lines: $(grep -c 'Error [0-9]' $B/make.log)"
grep -E "fatal error|error:" $B/make.log | sort -u | head -6 | sed 's/^/    /'
for a in $B/src/.libs/libstdc++.a $B/libsupc++/.libs/libsupc++.a; do
  [ -f "$a" ] && printf "  %-56s %8s bytes  HA=%s LO=%s\n" "$(basename $a)" "$(stat -c%s $a)" \
    "$(ppc-morphos-readelf -r $a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
    "$(ppc-morphos-readelf -r $a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
done

echo
echo "##### 4. which HAVE_* are newly defined? #####"
NEW=$B/include/ppc-morphos/bits/c++config.h
[ -f "$NEW" ] || NEW=$(find $B -name c++config.h | head -1)
printf "  new header: %s\n" "$NEW"
grep -o '^#define _GLIBCXX_[A-Z0-9_]*' "$OLD" | sort -u > $W/old.txt
grep -o '^#define _GLIBCXX_[A-Z0-9_]*' "$NEW" | sort -u > $W/new.txt
comm -13 $W/old.txt $W/new.txt | sed 's/#define //' > $W/added.txt
printf "  newly defined: %s\n" "$(wc -l < $W/added.txt)"
cat $W/added.txt | sed 's/^/    /'
printf "  no longer defined: %s\n" "$(comm -23 $W/old.txt $W/new.txt | wc -l)"
comm -23 $W/old.txt $W/new.txt | sed 's/#define /    -/'

echo
echo "##### 5. HAZARD: which newly defined ones name a symbol the archives LACK? #####"
: > $W/syms.txt
for a in $NL/libcwos.a $NL/libglosswos.a $NL/libm.a $L/libgccwos.a; do
  [ -f "$a" ] && ppc-morphos-nm "$a" 2>/dev/null | awk '$2=="T"||$2=="W"{print $3}' >> $W/syms.txt
done
sort -u $W/syms.txt -o $W/syms.txt
grep -E "_GLIBCXX_(HAVE|USE)_" $W/added.txt | sed 's/_GLIBCXX_HAVE_//; s/_GLIBCXX_USE_//' | while read p; do
  f=$(echo "$p" | tr 'A-Z' 'a-z')
  case "$f" in *_h) continue ;; esac
  if grep -qx "$f" $W/syms.txt; then
    printf "    %-22s defined in the libs: yes\n" "$f"
  else
    printf "    %-22s defined in the libs: NO  <-- would break at link time\n" "$f"
  fi
done
