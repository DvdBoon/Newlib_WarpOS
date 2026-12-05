#!/bin/sh
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
LB=/mnt/d/tmp/libgloss-ll-build
NB=/mnt/d/tmp/newlib-rl-build
NL=/gg/ppc-warpos/newlib/lib
I=$S/newlib/libc/include
D=/mnt/d/tmp/cxxtest

echo "##### 1. place it in the libgloss source tree #####"
cp /mnt/d/tmp/pathconf.c $S/libgloss/warpos/pathconf.c
ls -l $S/libgloss/warpos/pathconf.c | sed 's/^/  /'

echo "  --- add it to Makefile.in's OBJS ---"
if grep -q "pathconf.o" $S/libgloss/warpos/Makefile.in; then
  echo "    already listed"
else
  cp -p $S/libgloss/warpos/Makefile.in $S/libgloss/warpos/Makefile.in.pre-pathconf
  sed -i 's/^OBJS = chown.o close.o/OBJS = chown.o close.o pathconf.o/' $S/libgloss/warpos/Makefile.in
  grep -n "^OBJS" $S/libgloss/warpos/Makefile.in | sed 's/^/    /'
fi

echo
echo "##### 2. compile it #####"
cd $LB || exit 1
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable \
  -I. -I$S/libgloss -I$NB/targ-include -I$I \
  -c $S/libgloss/warpos/pathconf.c -o $LB/pathconf.o 2>&1 | head -8
echo "  exit: $?   object: $(stat -c%s $LB/pathconf.o 2>/dev/null) bytes"
printf "  HA=%s LO=%s   defines: %s\n" \
  "$(ppc-morphos-readelf -r $LB/pathconf.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $LB/pathconf.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)" \
  "$(ppc-morphos-nm $LB/pathconf.o 2>/dev/null | grep ' T ' | awk '{print $3}' | tr '\n' ' ')"
printf "  needs: %s\n" "$(ppc-morphos-nm $LB/pathconf.o 2>/dev/null | grep ' U ' | awk '{print $2}' | tr '\n' ' ')"

echo
echo "##### 3. into the archive and the installed copy #####"
echo pathconf.o >> $LB/objs2.txt
ppc-morphos-ar r $LB/libglosswos.a $LB/pathconf.o && ppc-morphos-ranlib $LB/libglosswos.a
cp -p $NL/libglosswos.a $NL/libglosswos.a.pre-pathconf 2>/dev/null
ppc-morphos-ar r $NL/libglosswos.a $LB/pathconf.o && ppc-morphos-ranlib $NL/libglosswos.a
ppc-morphos-strip --strip-debug $NL/libglosswos.a; ppc-morphos-ranlib $NL/libglosswos.a
printf "  installed libglosswos.a: %s bytes, %s members, pathconf defined=%s\n" \
  "$(stat -c%s $NL/libglosswos.a)" "$(ppc-morphos-ar t $NL/libglosswos.a | wc -l)" \
  "$(ppc-morphos-nm $NL/libglosswos.a 2>/dev/null | grep -cE ' T pathconf$')"

echo
echo "##### 4. is pathconf still undefined in the C++ link? #####"
V=/mnt/d/tmp/wosstart; H=/mnt/d/tmp/hellotest
LD=/home/dennis/bu-ppc-install/bin/ppc-warpos-ld
SPEC="-L/gg/ppc-warpos/newlib/lib -L/gg/ppc-warpos/lib"
CXXLIBS="-lstdc++ -lsupc++ -lgccwos -lm -lglosswos -lcwos -lglosswos -lgccwos"
rm -f $D/tmo2.exe
$LD -s -o $D/tmo2.exe $V/wosstart68k.o $H/startupwos.o $D/tmo.o $SPEC $CXXLIBS \
   /gg/ppc-warpos/lib/end.o > $D/t2.out 2> $D/t2.trace
echo "  ld exit: $?"
printf "  pathconf still undefined: %s\n" "$(grep -c 'undefined reference to .pathconf' $D/t2.trace)"
echo "  remaining undefined references:"
grep -oE "undefined reference to \`[^']+'" $D/t2.trace | sort -u | sed 's/^/    /'
