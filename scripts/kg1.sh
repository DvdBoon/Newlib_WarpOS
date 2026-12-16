#!/bin/sh
export PATH=/gg/bin:$PATH
SRC=/mnt/d/tmp/gcc9src/sdk-source/gcc9/gcc-9.2.0/libgcc/config/rs6000
O=/mnt/d/tmp/gthrfix
WL=/gg/ppc-warpos/lib
LG=/mnt/d/tmp/libgcc-rel-build
G=/mnt/d/tmp/gcctest
V=/mnt/d/tmp/wosstart
S=/mnt/d/tmp/hellotest
LD=/home/dennis/bu-ppc-install/bin/ppc-amigaos-ld
SPEC="-L/gg/ppc-warpos/newlib/lib -L/gg/ppc-warpos/lib"
LIBS="-lgccwos -lm -lglosswos -lcwos -lglosswos -lgccwos"

echo "##### 1. apply #####"
python3 -I /mnt/d/tmp/patch_keystore.py || exit 1

echo
echo "##### 2. the diff #####"
diff -u $SRC/gthr-morphos.c.pre-keystore $SRC/gthr-morphos.c | sed 's/^/  /'

echo
echo "##### 3. compile #####"
cp $SRC/gthr-morphos.c $O/fixed/
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable \
  -I$O/fixed -I/gg/os-include -I/gg/ppc-warpos/newlib/include \
  -c $O/fixed/gthr-morphos.c -o $O/fixed/gthr-morphos.o > $O/fixed/c2.log 2>&1
echo "  compile exit: $?   errors: $(grep -c 'error:' $O/fixed/c2.log)"
grep -E "error:|warning:" $O/fixed/c2.log | head -6 | sed 's/^/    /'
printf "  object %s bytes  HA=%s LO=%s  externals: %s\n" \
  "$(stat -c%s $O/fixed/gthr-morphos.o)" \
  "$(ppc-morphos-readelf -r $O/fixed/gthr-morphos.o | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $O/fixed/gthr-morphos.o | grep -c R_PPC_ADDR16_LO)" \
  "$(ppc-morphos-nm $O/fixed/gthr-morphos.o | grep ' U ' | awk '{print $2}' | tr '\n' ' ')"

echo
echo "##### 4. into both archives #####"
cp $O/fixed/gthr-morphos.o $O/gthr-morphos.o
ppc-morphos-ar r $WL/libgccwos.a $O/gthr-morphos.o && ppc-morphos-ranlib $WL/libgccwos.a
ppc-morphos-ar r $LG/libgcc.a    $O/gthr-morphos.o && ppc-morphos-ranlib $LG/libgcc.a
ppc-morphos-strip --strip-debug $WL/libgccwos.a; ppc-morphos-ranlib $WL/libgccwos.a
printf "  libgccwos.a %s bytes  members=%s  HA=%s LO=%s\n" "$(stat -c%s $WL/libgccwos.a)" \
  "$(ppc-morphos-ar t $WL/libgccwos.a | wc -l)" \
  "$(ppc-morphos-readelf -r $WL/libgccwos.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $WL/libgccwos.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"

echo
echo "##### 5. relink and deliver the timeout test #####"
rm -f $G/tmoc.exe
$LD -s -o $G/tmoc.exe $V/wosstart68k.o $S/startupwos.o $G/tmoc.o $SPEC $LIBS \
   /gg/ppc-warpos/lib/end.o > $G/tmoc.out 2> $G/tmoc.trace
echo "  ld exit: $?   size: $(stat -c%s $G/tmoc.exe 2>/dev/null)"
printf "  hard errors: %s\n" "$(grep -cE 'no equivalent|out of range|final link failed|undefined reference' $G/tmoc.trace)"
cp $G/tmoc.exe /mnt/d/Downloads/tmo_warpos.exe
ls -l /mnt/d/Downloads/tmo_warpos.exe | sed 's/^/  /'
