#!/bin/sh
export PATH=/gg/bin:$PATH
O=/mnt/d/tmp/gthrfix
SRC=/mnt/d/tmp/gcc9src/sdk-source/gcc9/gcc-9.2.0/libgcc/config/rs6000
GR=/mnt/d/tmp/gthrcmp/gcc9/gcc-9.2.0/libgcc/config/rs6000
CXX=/gg/ppc-warpos/newlib/include/c++/bits
D=/mnt/d/tmp/cxxtest

echo "##### 1. into the libgcc source tree #####"
for f in gthr-morphos.c gthr-morphos.h; do
  [ -f $SRC/$f ] && cp -p $SRC/$f $SRC/$f.mos-backup
  cp $O/$f $SRC/$f
  printf "  %-18s -> %s\n" "$f" "$SRC/$f"
done
# the asserts header the .c includes is only in his archive, not the SDK source
cp $GR/gthr-amigaos-asserts.h $SRC/gthr-amigaos-asserts.h
echo "  gthr-amigaos-asserts.h -> $SRC/ (was absent from the SDK source)"
ls -l $SRC/gthr-morphos.* $SRC/gthr-amigaos-asserts.h | sed 's/^/    /'

echo
echo "##### 2. into the C++ include tree the warpup specs actually read #####"
B=$CXX/gthr-default.h.mos-20190917
if [ ! -f $B ]; then cp -p $CXX/gthr-default.h $B; echo "  backed up -> $B"; else echo "  backup already exists: $B"; fi
cp $O/gthr-morphos.h $CXX/gthr-default.h
printf "  installed: %s lines, md5 %s, __gthr_morphos_ hits=%s\n" \
  "$(wc -l < $CXX/gthr-default.h)" "$(md5sum < $CXX/gthr-default.h | cut -c1-12)" \
  "$(grep -c '__gthr_morphos_' $CXX/gthr-default.h)"

echo
echo "##### 3. recompile the C++ test with plain --specs=warpup (no -I override) #####"
rm -f $D/c.o
ppc-morphos-g++ --specs=warpup -O2 -mrelocatable -std=c++11 \
  -c /mnt/d/tmp/cxxtest.cpp -o $D/c.o > $D/c.log 2>&1
echo "  compile exit: $?   errors: $(grep -c 'error:' $D/c.log)"
grep "error:" $D/c.log | head -6 | sed 's/^/    /'
if [ -f $D/c.o ]; then
  echo "  gthr symbols it now references:"
  ppc-morphos-nm $D/c.o | grep ' U ' | grep -oE "__gthr[a-z_0-9]+" | sort -u | sed 's/^/    /'
fi

echo
echo "##### 4. do they resolve against the patched object? #####"
ppc-morphos-nm $D/c.o 2>/dev/null | grep ' U ' | grep -oE "__gthread_[a-z_0-9]+" | sort -u > /tmp/need
ppc-morphos-nm $O/after/gthr-morphos.o | grep ' T ' | awk '{print $3}' | sort -u > /tmp/have
while read s; do printf "  %-38s %s\n" "$s" "$(grep -cx "$s" /tmp/have)"; done < /tmp/need
echo "  unresolved:"
comm -23 /tmp/need /tmp/have | sed 's/^/    /'
echo "  (nothing listed = all resolved)"
