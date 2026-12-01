#!/bin/sh
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
B=/mnt/d/tmp/newlib-rel-build
P=/gg/ppc-warpos/newlib/lib

echo "##### is my raise.o already a dummy? #####"
T=/tmp/rs; rm -rf $T; mkdir -p $T; cd $T
ppc-morphos-ar x $B/libc.a lib_a-raise.o 2>/dev/null
printf "mine: %s bytes, dummy symbol: %s\n" \
  "$(stat -c%s lib_a-raise.o 2>/dev/null)" \
  "$(ppc-morphos-nm lib_a-raise.o 2>/dev/null | grep -oE '_dummy_[a-z_]+' | head -1)"

echo
echo "##### reconfigure with the two PROVIDED defines #####"
rm -rf $B; mkdir -p $B; cd $B || exit 1
$S/newlib/configure --host=ppc-morphos \
  --enable-newlib-mb --enable-newlib-io-c99-formats --disable-shared \
  --disable-multilib --disable-dependency-tracking --enable-newlib-long-time_t \
  CC=ppc-morphos-gcc \
  CFLAGS='--specs=warpup -O2 -mrelocatable -DMALLOC_PROVIDED -DSIGNAL_PROVIDED' \
  LDFLAGS='--specs=warpup' CPPFLAGS='--specs=warpup' > $B/conf.out 2>&1
echo "configure exit: $?"
grep -nE "^CFLAGS *=" $B/Makefile | head -1

echo
echo "##### build #####"
make -k -j"$(nproc)" > $B/make4.log 2>&1
echo "make exit: $?"
printf "errors: %s   relocatable errs: %s\n" \
  "$(grep -c 'Error [0-9]' $B/make4.log)" \
  "$(grep -c 'relocation cannot be done' $B/make4.log)"
grep -n "Error [0-9]" $B/make4.log | head -5

echo
echo "##### checks #####"
printf "libc.a: %s members  HA=%s LO=%s  %s bytes\n" \
  "$(ppc-morphos-ar t $B/libc.a 2>/dev/null | wc -l)" \
  "$(ppc-morphos-readelf -r $B/libc.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $B/libc.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)" \
  "$(stat -c%s $B/libc.a 2>/dev/null)"
printf "still references _sbrk_r? %s\n" \
  "$(ppc-morphos-nm -A $B/libc.a 2>/dev/null | grep -c ' U _sbrk_r$')"
printf "printf present: %s\n" \
  "$(ppc-morphos-nm $B/libc.a 2>/dev/null | grep -cE ' T printf$')"

echo
echo "##### remaining member-size mismatches vs the prebuilt (>2x) #####"
T2=/tmp/cmp2; rm -rf $T2; mkdir -p $T2/pre $T2/mine
(cd $T2/pre && ppc-morphos-ar x $P/libcwos.a 2>/dev/null)
(cd $T2/mine && ppc-morphos-ar x $B/libc.a 2>/dev/null)
n=0
for f in $T2/pre/*.o; do
  b=$(basename $f); ps=$(stat -c%s "$f"); ms=$(stat -c%s "$T2/mine/$b" 2>/dev/null)
  [ -z "$ms" ] && continue
  if [ "$ps" -lt 800 ] && [ "$ms" -gt 1600 ]; then
    printf "  %-26s prebuilt=%-6s mine=%s\n" "$b" "$ps" "$ms"; n=$((n+1))
  fi
done
[ "$n" = "0" ] && echo "  (none)"
