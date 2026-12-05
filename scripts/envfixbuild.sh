#!/bin/sh
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rl-build
B=/mnt/d/tmp/newlib-rl-build/libc/stdlib
R=/mnt/d/tmp/Newlib_WarpOS-git/newlib
NL=/gg/ppc-warpos/newlib/lib
L=/gg/ppc-warpos/lib
V=/mnt/d/tmp/wosstart
G=/mnt/d/tmp/gcctest
LD=/home/dennis/bu-ppc-install/bin/ppc-warpos-ld
K=/mnt/d/tmp/envfix
P=$K/patchlib
rm -rf $K; mkdir -p $K $P

DEFS='-DPACKAGE_NAME="newlib" -DPACKAGE_TARNAME="newlib" -DPACKAGE_VERSION="3.2.0" -DPACKAGE_BUGREPORT="" -DPACKAGE_URL=""'
BASE='-fno-builtin -DMISSING_SYSCALL_NAMES -DHAVE_INIT_FINI --specs=warpup -O2 -mrelocatable -DMALLOC_PROVIDED'

echo "##### 1. rebuild the two changed libc objects (named as the archive members) #####"
for b in getenv_r setenv_r; do
  ( cd $B && ppc-morphos-gcc $DEFS -I$R/stdlib -I. -I$S/newlib/libc/stdlib $BASE -Wall -Wextra \
      -c $R/stdlib/$b.c -o $K/lib_a-$b.o ) > $K/$b.log 2>&1
  printf "  %-10s exit %s  %6s b  errors %s  warnings %s  HA=%s LO=%s\n" "$b" "$?" \
    "$([ -f $K/lib_a-$b.o ] && stat -c%s $K/lib_a-$b.o || echo NONE)" \
    "$(grep -c 'error:' $K/$b.log)" "$(grep -c 'warning:' $K/$b.log)" \
    "$(ppc-morphos-readelf -r $K/lib_a-$b.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
    "$(ppc-morphos-readelf -r $K/lib_a-$b.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
  grep -E 'error:|warning:' $K/$b.log | head -4 | sed 's/^/      /'
done
for b in getenv_r setenv_r; do [ -f $K/lib_a-$b.o ] || { echo "  missing object, stopping"; exit 1; }; done

echo
echo "##### 2. archive from the installed libcwos.a, replacing just those two #####"
cp $NL/libcwos.a $K/patched.a
( cd $K && ppc-morphos-ar r patched.a lib_a-getenv_r.o lib_a-setenv_r.o ) 2>&1 | sed 's|^|    |'
ppc-morphos-ranlib $K/patched.a
cp $K/patched.a $P/libcwos.a
ppc-morphos-strip --strip-debug $P/libcwos.a 2> $K/strip.err
ppc-morphos-ranlib $P/libcwos.a
printf "  installed %s b -> patched %s b   members %s -> %s\n" \
  "$(stat -c%s $NL/libcwos.a)" "$(stat -c%s $P/libcwos.a)" \
  "$(ppc-morphos-ar t $NL/libcwos.a | wc -l)" "$(ppc-morphos-ar t $P/libcwos.a | wc -l)"
[ -s $K/strip.err ] && sed 's/^/    strip: /' $K/strip.err

echo
echo "##### 3. exactly which members differ from the installed archive #####"
rm -rf $K/a_i $K/a_n; mkdir -p $K/a_i $K/a_n
( cd $K/a_i && ppc-morphos-ar x $NL/libcwos.a )
( cd $K/a_n && ppc-morphos-ar x $P/libcwos.a )
diffn=0; : > $K/which.txt
for f in $K/a_i/*.o; do
  m=$(basename $f)
  if [ -f "$K/a_n/$m" ]; then
    cmp -s "$f" "$K/a_n/$m" || { diffn=$((diffn+1)); echo "$m" >> $K/which.txt; }
  else echo "MISSING $m" >> $K/which.txt; diffn=$((diffn+1)); fi
done
printf "  differing: %s of %s\n" "$diffn" "$(ls -1 $K/a_i/*.o | wc -l)"
sort $K/which.txt | sed 's/^/      /'

echo
echo "##### 4. build and link the probe against the patched archive #####"
ppc-morphos-gcc --specs=warpup -O2 -Wall -c $G/envtest.c -o $K/envtest.o 2> $K/et.log
printf "  compile exit %s  errors %s  warnings %s\n" "$?" \
  "$(grep -c 'error:' $K/et.log)" "$(grep -c 'warning:' $K/et.log)"
grep -E 'error:|warning:' $K/et.log | head -8 | sed 's/^/    /'
[ -f $K/envtest.o ] || exit 1
$LD -s -o $K/envtest.exe $V/wosstart68k.o $L/startupwos.o $K/envtest.o \
   -L$P -L$NL -L$L -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
   -y getenv -y setenv -y unsetenv -y putenv -y _findenv_r > $K/l.out 2> $K/l.err
printf "  ld exit %s  size %s  undefined %s\n" "$?" \
  "$(stat -c%s $K/envtest.exe 2>/dev/null)" "$(grep -c 'undefined reference' $K/l.err)"
grep -m6 'undefined reference' $K/l.err | sed 's/^/    /'
echo "  --- which archive supplied each symbol (patchlib = the fix) ---"
cat $K/l.out $K/l.err 2>/dev/null | grep -E "definition of (getenv|setenv|unsetenv|putenv|_findenv_r)" | sed 's/^/      /'

echo
echo "##### 5. deliver #####"
if [ -s $K/envtest.exe ]; then
  cp $K/envtest.exe /mnt/d/Downloads/envtest.exe
  printf "  delivered %s bytes, copy matches: %s\n" \
    "$(stat -c%s /mnt/d/Downloads/envtest.exe)" \
    "$(cmp -s $K/envtest.exe /mnt/d/Downloads/envtest.exe && echo yes || echo NO)"
fi
printf "  /gg untouched: installed libcwos.a still %s b\n" "$(stat -c%s $NL/libcwos.a)"
