#!/bin/sh
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
B=/mnt/d/tmp/newlib-rel-build
P=/gg/ppc-warpos/newlib/lib

rm -rf $B; mkdir -p $B; cd $B || exit 1
# Exactly the user's recorded configure, plus cross-build flags, plus
# -mrelocatable and the -DMALLOC_PROVIDED his README specifies.  No
# SIGNAL_PROVIDED (my error) and no initfinit_array override (also my error:
# his lib_a-init.o is empty, so HAVE_INITFINI_ARRAY was undefined).
$S/newlib/configure --host=ppc-morphos \
  --enable-newlib-mb --enable-newlib-io-c99-formats --disable-shared \
  --disable-multilib --disable-dependency-tracking --enable-newlib-long-time_t \
  CC=ppc-morphos-gcc \
  CFLAGS='--specs=warpup -O2 -mrelocatable -DMALLOC_PROVIDED' \
  LDFLAGS='--specs=warpup' CPPFLAGS='--specs=warpup' > $B/conf.out 2>&1
echo "configure exit: $?"
grep -n "HAVE_INITFINI_ARRAY" $B/newlib.h

make -k -j"$(nproc)" > $B/make6.log 2>&1
echo "make exit: $?   errors: $(grep -c 'Error [0-9]' $B/make6.log)"

printf "libc.a: %s members  HA=%s LO=%s\n" \
  "$(ppc-morphos-ar t $B/libc.a 2>/dev/null | wc -l)" \
  "$(ppc-morphos-readelf -r $B/libc.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $B/libc.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"

echo
echo "##### DOES MY SYMBOL SET NOW MATCH THE PREBUILT? #####"
diff <(ppc-morphos-nm $P/libcwos.a 2>/dev/null | grep -E " [TDBCRW] " | awk '{print $3}' | sort -u) \
     <(ppc-morphos-nm $B/libc.a    2>/dev/null | grep -E " [TDBCRW] " | awk '{print $3}' | sort -u) \
     > /tmp/fd.txt
printf "  defined: only-prebuilt=%s  only-mine=%s\n" \
  "$(grep -c '^<' /tmp/fd.txt)" "$(grep -c '^>' /tmp/fd.txt)"
cat /tmp/fd.txt | head -10 | sed 's/^/    /'
diff <(ppc-morphos-nm $P/libcwos.a 2>/dev/null | grep " U " | awk '{print $2}' | sort -u) \
     <(ppc-morphos-nm $B/libc.a    2>/dev/null | grep " U " | awk '{print $2}' | sort -u) \
     > /tmp/fu.txt
printf "  undefined: only-prebuilt=%s  only-mine=%s\n" \
  "$(grep -c '^<' /tmp/fu.txt)" "$(grep -c '^>' /tmp/fu.txt)"
cat /tmp/fu.txt | head -10 | sed 's/^/    /'
