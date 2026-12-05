#!/bin/sh
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
LB=/mnt/d/tmp/libgloss-ll-build
NB=/mnt/d/tmp/newlib-rl-build
NL=/gg/ppc-warpos/newlib/lib
I=$S/newlib/libc/include
D=/mnt/d/tmp/cxxtest

cp /mnt/d/tmp/pathconf.c $S/libgloss/warpos/pathconf.c

echo "##### compile #####"
cd $LB || exit 1
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable \
  -I. -I$S/libgloss -I$NB/targ-include -I$I \
  -c $S/libgloss/warpos/pathconf.c -o $LB/pathconf.o > $LB/pc.log 2>&1
echo "  exit: $?   errors: $(grep -c 'error:' $LB/pc.log)"
grep -E "error:|warning:" $LB/pc.log | head -6 | sed 's/^/    /'
printf "  object %s bytes  HA=%s LO=%s\n" "$(stat -c%s $LB/pathconf.o 2>/dev/null)" \
  "$(ppc-morphos-readelf -r $LB/pathconf.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $LB/pathconf.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
printf "  defines: %s\n" "$(ppc-morphos-nm $LB/pathconf.o 2>/dev/null | grep ' T ' | awk '{print $3}' | tr '\n' ' ')"
printf "  needs:   %s\n" "$(ppc-morphos-nm $LB/pathconf.o 2>/dev/null | grep ' U ' | awk '{print $2}' | tr '\n' ' ')"

[ -f $LB/pathconf.o ] || exit 1

echo
echo "##### into the build archive and the installed one #####"
grep -q "^pathconf.o$" $LB/objs2.txt || echo pathconf.o >> $LB/objs2.txt
ppc-morphos-ar r $LB/libglosswos.a $LB/pathconf.o && ppc-morphos-ranlib $LB/libglosswos.a
[ -f $NL/libglosswos.a.pre-pathconf ] || cp -p $NL/libglosswos.a $NL/libglosswos.a.pre-pathconf
ppc-morphos-ar r $NL/libglosswos.a $LB/pathconf.o && ppc-morphos-ranlib $NL/libglosswos.a
ppc-morphos-strip --strip-debug $NL/libglosswos.a; ppc-morphos-ranlib $NL/libglosswos.a
printf "  installed libglosswos.a: %s bytes, %s members, pathconf defined=%s\n" \
  "$(stat -c%s $NL/libglosswos.a)" "$(ppc-morphos-ar t $NL/libglosswos.a | wc -l)" \
  "$(ppc-morphos-nm $NL/libglosswos.a 2>/dev/null | grep -cE ' T pathconf$')"

echo
echo "##### the C++ link that needed it #####"
V=/mnt/d/tmp/wosstart; H=/mnt/d/tmp/hellotest
LD=/home/dennis/bu-ppc-install/bin/ppc-warpos-ld
SPEC="-L/gg/ppc-warpos/newlib/lib -L/gg/ppc-warpos/lib"
CXXLIBS="-lstdc++ -lsupc++ -lgccwos -lm -lglosswos -lcwos -lglosswos -lgccwos"
rm -f $D/tmo2.exe
$LD -s -o $D/tmo2.exe $V/wosstart68k.o $H/startupwos.o $D/tmo.o $SPEC $CXXLIBS \
   /gg/ppc-warpos/lib/end.o > $D/t2.out 2> $D/t2.trace
echo "  ld exit: $?   size: $(stat -c%s $D/tmo2.exe 2>/dev/null)"
echo "  the actual ppc-warpos-ld diagnostics:"
grep "ppc-warpos-ld:" $D/t2.trace | sort -u | head -12 | sed 's/^/    /'
