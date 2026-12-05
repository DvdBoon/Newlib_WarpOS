#!/bin/sh
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
R=/mnt/d/tmp/Newlib_WarpOS-git/newlib
B=/mnt/d/tmp/newlib-rl-build/libc
NL=/gg/ppc-warpos/newlib/lib
L=/gg/ppc-warpos/lib
V=/mnt/d/tmp/wosstart
G=/mnt/d/tmp/gcctest
LD=/home/dennis/bu-ppc-install/bin/ppc-warpos-ld
K=/mnt/d/tmp/n11
P=$K/patchlib
rm -rf $K; mkdir -p $K $P

DEFS='-DPACKAGE_NAME="newlib" -DPACKAGE_TARNAME="newlib" -DPACKAGE_VERSION="3.2.0" -DPACKAGE_BUGREPORT="" -DPACKAGE_URL=""'
BASE='-fno-builtin -DMISSING_SYSCALL_NAMES -DHAVE_INIT_FINI --specs=warpup -O2 -mrelocatable -DMALLOC_PROVIDED'

echo "##### 1. build fdopen.c (already committed in a992b95) #####"
( cd $B/stdio && ppc-morphos-gcc $DEFS -I$R/stdio -I. -I$S/newlib/libc/stdio $BASE -Wall -Wextra \
    -c $R/stdio/fdopen.c -o $K/lib_a-fdopen.o ) > $K/fdopen.log 2>&1
printf "  exit %s  %s b  errors %s  warnings %s  HA=%s LO=%s\n" "$?" \
  "$([ -f $K/lib_a-fdopen.o ] && stat -c%s $K/lib_a-fdopen.o || echo NONE)" \
  "$(grep -c 'error:' $K/fdopen.log)" "$(grep -c 'warning:' $K/fdopen.log)" \
  "$(ppc-morphos-readelf -r $K/lib_a-fdopen.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $K/lib_a-fdopen.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
grep -E 'error:|warning:' $K/fdopen.log | head -6 | sed 's/^/      /'
[ -f $K/lib_a-fdopen.o ] || exit 1
echo "  does it now import __maxfd?"
ppc-morphos-nm --undefined-only $K/lib_a-fdopen.o | sed 's/^/      /'

echo
echo "##### 2. patch a LOCAL copy of the installed archive #####"
cp $NL/libcwos.a $P/libcwos.a
( cd $K && ppc-morphos-ar r $P/libcwos.a lib_a-fdopen.o ) 2>&1 | sed 's/^/    /'
ppc-morphos-ranlib $P/libcwos.a
ppc-morphos-strip --strip-debug $P/libcwos.a 2>/dev/null
ppc-morphos-ranlib $P/libcwos.a
printf "  installed %s b -> patched %s b, members %s\n" \
  "$(stat -c%s $NL/libcwos.a)" "$(stat -c%s $P/libcwos.a)" "$(ppc-morphos-ar t $P/libcwos.a | wc -l)"

echo
echo "##### 3. which members differ from the installed archive #####"
rm -rf $K/a_i $K/a_n; mkdir -p $K/a_i $K/a_n
( cd $K/a_i && ppc-morphos-ar x $NL/libcwos.a )
( cd $K/a_n && ppc-morphos-ar x $P/libcwos.a )
d=0; : > $K/which.txt
for f in $K/a_i/*.o; do
  m=$(basename $f)
  cmp -s "$f" "$K/a_n/$m" || { d=$((d+1)); echo "$m" >> $K/which.txt; }
done
printf "  differing: %s of %s\n" "$d" "$(ls -1 $K/a_i/*.o | wc -l)"
sort $K/which.txt | sed 's/^/      /'

echo
echo "##### 4. build and link the 10-block probe #####"
ppc-morphos-gcc --specs=warpup -O2 -Wall -c $G/envtest.c -o $K/envtest.o 2> $K/et.log
printf "  compile exit %s  errors %s  warnings %s\n" "$?" \
  "$(grep -c 'error:' $K/et.log)" "$(grep -c 'warning:' $K/et.log)"
grep -E 'error:|warning:' $K/et.log | head -8 | sed 's/^/    /'
[ -f $K/envtest.o ] || exit 1
$LD -s -o $K/envtest.exe $V/wosstart68k.o $L/startupwos.o $K/envtest.o \
   -L$P -L$NL -L$L -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
   -y _fdopen_r -y fdopen > $K/l.out 2> $K/l.err
printf "  ld exit %s  size %s  undefined %s\n" "$?" \
  "$(stat -c%s $K/envtest.exe 2>/dev/null)" "$(grep -c 'undefined reference' $K/l.err)"
grep -m4 'undefined reference' $K/l.err | sed 's/^/    /'
cat $K/l.out $K/l.err 2>/dev/null | grep -E "definition of (fdopen|_fdopen_r)" | sed 's/^/      /'

echo
echo "##### 5. deliver #####"
if [ -s $K/envtest.exe ]; then
  cp $K/envtest.exe /mnt/d/Downloads/envtest.exe
  printf "  delivered %s b, copy matches: %s\n" "$(stat -c%s /mnt/d/Downloads/envtest.exe)" \
    "$(cmp -s $K/envtest.exe /mnt/d/Downloads/envtest.exe && echo yes || echo NO)"
fi
printf "  /gg still %s b (unchanged by this step)\n" "$(stat -c%s $NL/libcwos.a)"
