#!/bin/sh
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rl-build
LB=/mnt/d/tmp/libgloss-ll-build
G=/mnt/d/tmp/gcctest
V=/mnt/d/tmp/wosstart
O=/mnt/d/tmp/hellotest
B=/mnt/d/tmp/libgcc-rel-build
LD=/home/dennis/bu-ppc-install/bin/ppc-warpos-ld
I=$S/newlib/libc/include

echo "##### 1. configure newlib with long-long IO added #####"
rm -rf $NB; mkdir -p $NB; cd $NB || exit 1
$S/newlib/configure --host=ppc-morphos \
  --enable-newlib-mb --enable-newlib-io-c99-formats \
  --enable-newlib-io-long-long \
  --disable-shared --disable-multilib --disable-dependency-tracking \
  --enable-newlib-long-time_t \
  CC=ppc-morphos-gcc \
  CFLAGS='--specs=warpup -O2 -mrelocatable -DMALLOC_PROVIDED' \
  LDFLAGS='--specs=warpup' CPPFLAGS='--specs=warpup' \
  libc_cv_initfinit_array=no > $NB/conf.log 2>&1
echo "  configure exit: $?"
grep -n "_WANT_IO_LONG_LONG\|_WANT_IO_C99_FORMATS" $NB/newlib.h | sed 's/^/    /'

echo
echo "##### 2. make #####"
make -k -j"$(nproc)" > $NB/make.log 2>&1
echo "  make exit: $?   errors: $(grep -c 'Error [0-9]' $NB/make.log)"
printf "  libc.a: %s members  HA=%s LO=%s\n" \
  "$(ppc-morphos-ar t $NB/libc.a 2>/dev/null | wc -l)" \
  "$(ppc-morphos-readelf -r $NB/libc.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $NB/libc.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"

echo
echo "##### 3. rebuild libgloss against the new targ-include #####"
rm -rf $LB; mkdir -p $LB; cd $LB || exit 1
cp /mnt/d/tmp/libgloss-rel-build/objs2.txt $LB/ 2>/dev/null
INC="-I. -I$S/libgloss -I$NB/targ-include -I$I"
OK=0; FAIL=0
for o in $(cat $LB/objs2.txt 2>/dev/null); do
  c=$(echo "$o" | sed 's/\.o$/.c/'); src=$S/libgloss/warpos/$c
  [ -f "$src" ] || continue
  if ppc-morphos-gcc --specs=warpup -O2 -mrelocatable $INC -c "$src" -o "$LB/$o" \
       >/dev/null 2>&1; then OK=$((OK+1)); else FAIL=$((FAIL+1)); fi
done
ppc-morphos-ar rc $LB/libglosswos.a $LB/*.o 2>/dev/null
ppc-morphos-ranlib $LB/libglosswos.a 2>/dev/null
printf "  compiled=%s failed=%s members=%s HA=%s LO=%s\n" "$OK" "$FAIL" \
  "$(ppc-morphos-ar t $LB/libglosswos.a 2>/dev/null | wc -l)" \
  "$(ppc-morphos-readelf -r $LB/libglosswos.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $LB/libglosswos.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"

echo
echo "##### 4. relink needgcc #####"
rm -f $G/needgcc3.exe
$LD -o $G/needgcc3.exe \
   $V/wosstart68k.o $O/startupwos.o $G/needgcc.o \
   -L$B -L$NB -L$LB \
   -lgcc -lm -lglosswos -lc -lglosswos -lgcc \
   /gg/ppc-warpos/lib/end.o > $G/ng3.out 2> $G/ng3.trace
echo "  ld exit: $?   size: $(stat -c%s $G/needgcc3.exe 2>/dev/null)"
printf "  hard errors: %s\n" "$(grep -cE 'no equivalent|out of range|final link failed|undefined reference' $G/ng3.trace)"
cp $G/needgcc3.exe /mnt/d/Downloads/needgcc_ll_warpos.exe 2>/dev/null
ls -l /mnt/d/Downloads/needgcc_ll_warpos.exe 2>/dev/null | sed 's/^/  /'
