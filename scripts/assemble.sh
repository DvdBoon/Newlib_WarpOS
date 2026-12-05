#!/bin/sh
export PATH=/gg/bin:$PATH
K=/mnt/d/tmp/newlib-rl-build
LK=/mnt/d/tmp/lockfix
NL=/gg/ppc-warpos/newlib/lib
L=/gg/ppc-warpos/lib
V=/mnt/d/tmp/wosstart
G=/mnt/d/tmp/gcctest
LD=/home/dennis/bu-ppc-install/bin/ppc-warpos-ld
P=/mnt/d/tmp/lockpatch
rm -rf $P; mkdir -p $P

echo "##### 1. libcwos.a from the fresh build, minus newlib's dummy lock.o #####"
cp $K/libc.a $P/libcwos.a
echo "  before: $(ppc-morphos-ar t $P/libcwos.a | wc -l) members"
ppc-morphos-ar d $P/libcwos.a lib_a-lock.o
ppc-morphos-ranlib $P/libcwos.a
echo "  after ar d lib_a-lock.o: $(ppc-morphos-ar t $P/libcwos.a | wc -l) members"
ppc-morphos-strip --strip-debug $P/libcwos.a 2>/dev/null
ppc-morphos-ranlib $P/libcwos.a
printf "  stripped: %s b   HA=%s LO=%s\n" "$(stat -c%s $P/libcwos.a)" \
  "$(ppc-morphos-readelf -r $P/libcwos.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $P/libcwos.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
echo "  any lock.o left? $(ppc-morphos-ar t $P/libcwos.a | grep -cx 'lib_a-lock.o')"

echo
echo "##### 2. libglosswos.a from the installed one, plus lockwos.o #####"
cp $NL/libglosswos.a $P/libglosswos.a
echo "  before: $(ppc-morphos-ar t $P/libglosswos.a | wc -l) members"
( cd $LK && ppc-morphos-ar r $P/libglosswos.a lockwos.o ) 2>&1 | sed 's/^/    /'
ppc-morphos-ranlib $P/libglosswos.a
echo "  after: $(ppc-morphos-ar t $P/libglosswos.a | wc -l) members"
ppc-morphos-strip --strip-debug $P/libglosswos.a 2>/dev/null
ppc-morphos-ranlib $P/libglosswos.a
printf "  stripped: %s b (installed is %s b)   HA=%s LO=%s\n" \
  "$(stat -c%s $P/libglosswos.a)" "$(stat -c%s $NL/libglosswos.a)" \
  "$(ppc-morphos-readelf -r $P/libglosswos.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $P/libglosswos.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"

echo
echo "##### 3. who defines the retarget symbols now? #####"
for s in __retarget_lock_acquire_recursive __lock___sfp_recursive_mutex; do
  printf "  %-36s" "$s:"
  ppc-morphos-nm --defined-only -A $P/libcwos.a 2>/dev/null | grep -c " $s$" | tr '\n' ' '
  echo -n "in libcwos, "
  ppc-morphos-nm --defined-only -A $P/libglosswos.a 2>/dev/null | grep -c " $s$" | tr '\n' ' '
  echo "in libglosswos"
done

echo
echo "##### 4. relink twotask.exe against the patched pair #####"
$LD -s -o $P/twotask.exe $V/wosstart68k.o $L/startupwos.o /mnt/d/tmp/gate/twotask.o \
   -L$P -L$NL -L$L -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
   -y __retarget_lock_acquire_recursive -y __lock___sfp_recursive_mutex > $P/l.out 2> $P/l.err
printf "  ld exit %s  size %s  undefined %s\n" "$?" \
  "$(stat -c%s $P/twotask.exe 2>/dev/null)" "$(grep -c 'undefined reference' $P/l.err)"
grep -m6 'undefined reference' $P/l.err | sed 's/^/    /'
cat $P/l.out $P/l.err 2>/dev/null | grep "definition of" | sed 's#/home/dennis/bu-ppc-install/bin/ppc-warpos-ld: ##' | sed 's/^/    /'

echo
echo "##### 5. deliver #####"
if [ -s $P/twotask.exe ]; then
  cp $P/twotask.exe /mnt/d/Downloads/twotask.exe
  printf "  delivered %s b\n" "$(stat -c%s /mnt/d/Downloads/twotask.exe)"
fi
printf "  /gg untouched: libcwos.a %s b, libglosswos.a %s b\n" \
  "$(stat -c%s $NL/libcwos.a)" "$(stat -c%s $NL/libglosswos.a)"
echo "DONE"
