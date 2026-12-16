#!/bin/sh
export PATH=/gg/bin:$PATH
O=/mnt/d/tmp/gthrfix
WL=/gg/ppc-warpos/lib
G=/mnt/d/tmp/gcctest
V=/mnt/d/tmp/wosstart
S=/mnt/d/tmp/hellotest
D=/mnt/d/tmp/diagtest
C=/mnt/d/tmp/cxxtest
LG=/mnt/d/tmp/libgcc-rel-build
LD=/home/dennis/bu-ppc-install/bin/ppc-amigaos-ld
SPEC="-L/gg/ppc-warpos/newlib/lib -L/gg/ppc-warpos/lib"
LIBS="-lgccwos -lm -lglosswos -lcwos -lglosswos -lgccwos"
CXXLIBS="-lstdc++ -lsupc++ -lgccwos -lm -lglosswos -lcwos -lglosswos -lgccwos"
END=/gg/ppc-warpos/lib/end.o

echo "##### 1. put the fixed object into libgccwos.a (and the build copy) #####"
cp $O/fixed/gthr-morphos.o $O/gthr-morphos.o
ppc-morphos-ar r $WL/libgccwos.a $O/gthr-morphos.o && echo "  ar into installed: ok"
ppc-morphos-ranlib $WL/libgccwos.a
ppc-morphos-ar r $LG/libgcc.a $O/gthr-morphos.o && echo "  ar into build copy: ok"
ppc-morphos-ranlib $LG/libgcc.a
ppc-morphos-strip --strip-debug $WL/libgccwos.a; ppc-morphos-ranlib $WL/libgccwos.a
printf "  libgccwos.a: %s bytes  members=%s  HA=%s LO=%s\n" "$(stat -c%s $WL/libgccwos.a)" \
  "$(ppc-morphos-ar t $WL/libgccwos.a | wc -l)" \
  "$(ppc-morphos-readelf -r $WL/libgccwos.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $WL/libgccwos.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"

echo
echo "##### 2. compile and link the C timeout test #####"
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -c $G/tmoc.c -o $G/tmoc.o 2>&1 | head -5
echo "  compile exit: $?"
rm -f $G/tmoc.exe
$LD -s -o $G/tmoc.exe $V/wosstart68k.o $S/startupwos.o $G/tmoc.o $SPEC $LIBS $END \
   > $G/tmoc.out 2> $G/tmoc.trace
echo "  ld exit: $?   size: $(stat -c%s $G/tmoc.exe 2>/dev/null)"
printf "  hard errors: %s\n" "$(grep -cE 'no equivalent|out of range|final link failed|undefined reference' $G/tmoc.trace)"
grep -oE "undefined reference to [^ ]+" $G/tmoc.trace | sort -u | head | sed 's/^/    /'

echo
echo "##### 3. relink the others against the fixed archive #####"
for t in "hello:$S/hello.o:$LIBS:$S/hello_s.exe" \
         "diag4:$D/diag4.o:$LIBS:$D/diag4_s.exe" \
         "needgcc:$G/needgcc.o:$LIBS:$G/needgcc_s.exe" \
         "helpers:$G/helpers.o:$LIBS:$G/helpers_s.exe" \
         "cxxtest:$C/c.o:$CXXLIBS:$C/cxx_s.exe"; do
  n=$(echo "$t" | cut -d: -f1); obj=$(echo "$t" | cut -d: -f2)
  lib=$(echo "$t" | cut -d: -f3); out=$(echo "$t" | cut -d: -f4)
  rm -f $out
  $LD -s -o $out $V/wosstart68k.o $S/startupwos.o $obj $SPEC $lib $END \
     > /tmp/r.out 2> /tmp/r.trace
  printf "  %-9s ld=%s %8s bytes errors=%s\n" "$n" "$?" "$(stat -c%s $out 2>/dev/null)" \
    "$(grep -cE 'no equivalent|out of range|final link failed|undefined reference' /tmp/r.trace)"
done

echo
echo "##### 4. deliver #####"
cp $S/hello_s.exe   /mnt/d/Downloads/hello_warpos.exe
cp $D/diag4_s.exe   /mnt/d/Downloads/diag4_warpos.exe
cp $G/needgcc_s.exe /mnt/d/Downloads/needgcc_warpos.exe
cp $G/helpers_s.exe /mnt/d/Downloads/helpers_warpos.exe
cp $C/cxx_s.exe     /mnt/d/Downloads/cxxtest_warpos.exe
cp $G/tmoc.exe      /mnt/d/Downloads/tmo_warpos.exe 2>/dev/null
ls -l /mnt/d/Downloads/*_warpos.exe | sed 's/^/  /'
