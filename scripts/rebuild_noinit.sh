#!/bin/sh
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
B=/mnt/d/tmp/newlib-rel-build
P=/gg/ppc-warpos/newlib/lib

echo "##### what is the configure test, so I know what I am overriding? #####"
sed -n '595,620p' $S/newlib/configure.in

rm -rf $B; mkdir -p $B; cd $B || exit 1
$S/newlib/configure --host=ppc-morphos \
  --enable-newlib-mb --enable-newlib-io-c99-formats --disable-shared \
  --disable-multilib --disable-dependency-tracking --enable-newlib-long-time_t \
  CC=ppc-morphos-gcc \
  CFLAGS='--specs=warpup -O2 -mrelocatable -DMALLOC_PROVIDED' \
  LDFLAGS='--specs=warpup' CPPFLAGS='--specs=warpup' \
  libc_cv_initfinit_array=no > $B/conf.out 2>&1
echo "configure exit: $?"
grep -n "HAVE_INITFINI_ARRAY" $B/newlib.h

make -k -j"$(nproc)" > $B/make7.log 2>&1
echo "make exit: $?   errors: $(grep -c 'Error [0-9]' $B/make7.log)"
printf "libc.a: %s members  HA=%s LO=%s\n" \
  "$(ppc-morphos-ar t $B/libc.a 2>/dev/null | wc -l)" \
  "$(ppc-morphos-readelf -r $B/libc.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $B/libc.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"

echo
echo "##### symbol sets vs the prebuilt #####"
diff <(ppc-morphos-nm $P/libcwos.a 2>/dev/null | grep -E " [TDBCRW] " | awk '{print $3}' | sort -u) \
     <(ppc-morphos-nm $B/libc.a    2>/dev/null | grep -E " [TDBCRW] " | awk '{print $3}' | sort -u) > /tmp/g1.txt
diff <(ppc-morphos-nm $P/libcwos.a 2>/dev/null | grep " U " | awk '{print $2}' | sort -u) \
     <(ppc-morphos-nm $B/libc.a    2>/dev/null | grep " U " | awk '{print $2}' | sort -u) > /tmp/g2.txt
printf "  defined  : only-prebuilt=%s  only-mine=%s\n" "$(grep -c '^<' /tmp/g1.txt)" "$(grep -c '^>' /tmp/g1.txt)"
printf "  undefined: only-prebuilt=%s  only-mine=%s\n" "$(grep -c '^<' /tmp/g2.txt)" "$(grep -c '^>' /tmp/g2.txt)"
cat /tmp/g1.txt /tmp/g2.txt | head -12 | sed 's/^/    /'
echo "  --- is lib_a-init.o empty now, like yours? ---"
T=/tmp/ic; rm -rf $T; mkdir -p $T; cd $T
ppc-morphos-ar x $B/libc.a lib_a-init.o 2>/dev/null
printf "    mine: %s bytes, %s symbols\n" "$(stat -c%s lib_a-init.o 2>/dev/null)" \
  "$(ppc-morphos-nm lib_a-init.o 2>/dev/null | wc -l)"
