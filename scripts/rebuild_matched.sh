#!/bin/sh
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
B=/mnt/d/tmp/newlib-rel-build
P=/gg/ppc-warpos/newlib/lib

rm -rf $B; mkdir -p $B; cd $B || exit 1
$S/newlib/configure --host=ppc-morphos \
  --enable-newlib-mb --enable-newlib-io-c99-formats --disable-shared \
  --disable-multilib --disable-dependency-tracking --enable-newlib-long-time_t \
  CC=ppc-morphos-gcc \
  CFLAGS='--specs=warpup -O2 -mrelocatable -DMALLOC_PROVIDED' \
  LDFLAGS='--specs=warpup' CPPFLAGS='--specs=warpup' \
  libc_cv_initfinit_array=yes > $B/conf.out 2>&1
echo "configure exit: $?"
grep -n "HAVE_INITFINI_ARRAY" $B/newlib.h

make -k -j"$(nproc)" > $B/make5.log 2>&1
echo "make exit: $?   errors: $(grep -c 'Error [0-9]' $B/make5.log)"

echo
echo "##### checks #####"
printf "libc.a: %s members  HA=%s LO=%s\n" \
  "$(ppc-morphos-ar t $B/libc.a 2>/dev/null | wc -l)" \
  "$(ppc-morphos-readelf -r $B/libc.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $B/libc.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"

echo
echo "##### symbol sets now: mine vs prebuilt #####"
diff <(ppc-morphos-nm $P/libcwos.a 2>/dev/null | grep -E " [TDBCRW] " | awk '{print $3}' | sort -u) \
     <(ppc-morphos-nm $B/libc.a    2>/dev/null | grep -E " [TDBCRW] " | awk '{print $3}' | sort -u) \
     > /tmp/ad2.txt
printf "  only in prebuilt: %s   only in mine: %s\n" \
  "$(grep -c '^<' /tmp/ad2.txt)" "$(grep -c '^>' /tmp/ad2.txt)"
grep '^<' /tmp/ad2.txt | head -10 | sed 's/^/    /'
grep '^>' /tmp/ad2.txt | head -10 | sed 's/^/    /'
echo "  --- undefined differences ---"
diff <(ppc-morphos-nm $P/libcwos.a 2>/dev/null | grep " U " | awk '{print $2}' | sort -u) \
     <(ppc-morphos-nm $B/libc.a    2>/dev/null | grep " U " | awk '{print $2}' | sort -u) | head -10
