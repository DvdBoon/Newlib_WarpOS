#!/bin/sh
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rl-build
B=/mnt/d/tmp/libgloss-ll-build
R=/mnt/d/tmp/Newlib_WarpOS-git/libgloss
NL=/gg/ppc-warpos/newlib/lib
L=/gg/ppc-warpos/lib
V=/mnt/d/tmp/wosstart
G=/mnt/d/tmp/gcctest
LD=/home/dennis/bu-ppc-install/bin/ppc-warpos-ld
K=/mnt/d/tmp/glossfix2
P=$K/patchlib
rm -rf $K; mkdir -p $K $P

cd $B || exit 1
INC="-I. -I$S/libgloss -I$NB/targ-include -I$S/newlib/libc/include"
CHANGED="symlink link mkdir rename execve readlink chown malloc select unlink fstat fsync ftruncate isatty lseek read write dup dup2 fcntl ioctl bsdsocket"

echo "##### 1. rebuild the five changed objects #####"
for b in $CHANGED; do
  ppc-morphos-gcc --specs=warpup -O2 -mrelocatable $INC -c "$R/$b.c" -o "$K/$b.o" \
    > "$K/$b.log" 2>&1
  printf "  %-10s exit %s  %6s b  errors %s  warnings %s  HA=%s LO=%s\n" "$b" "$?" \
    "$([ -f $K/$b.o ] && stat -c%s $K/$b.o || echo NONE)" \
    "$(grep -c 'error:' $K/$b.log)" "$(grep -c 'warning:' $K/$b.log)" \
    "$(ppc-morphos-readelf -r $K/$b.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
    "$(ppc-morphos-readelf -r $K/$b.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
  grep -E 'error:|warning:' $K/$b.log | head -3 | sed 's/^/      /'
done
for b in $CHANGED; do [ -f $K/$b.o ] || { echo "  missing object, stopping"; exit 1; }; done

echo
echo "##### 2. archive from the installed one, replacing just those five #####"
cp $NL/libglosswos.a $K/patched.a
( cd $K && ppc-morphos-ar r patched.a $(for b in $CHANGED; do printf "%s.o " "$b"; done) ) 2>&1 | sed 's|^|    |'
ppc-morphos-ranlib $K/patched.a
cp $K/patched.a $P/libglosswos.a
ppc-morphos-strip --strip-debug $P/libglosswos.a 2> $K/strip.err
ppc-morphos-ranlib $P/libglosswos.a
printf "  installed %s b -> patched %s b   members %s -> %s\n" \
  "$(stat -c%s $NL/libglosswos.a)" "$(stat -c%s $P/libglosswos.a)" \
  "$(ppc-morphos-ar t $NL/libglosswos.a | wc -l)" "$(ppc-morphos-ar t $P/libglosswos.a | wc -l)"
[ -s $K/strip.err ] && sed 's/^/    strip: /' $K/strip.err

echo
echo "##### 3. exactly which members differ from the installed archive #####"
rm -rf $K/a_i $K/a_n; mkdir -p $K/a_i $K/a_n
( cd $K/a_i && ppc-morphos-ar x $NL/libglosswos.a )
( cd $K/a_n && ppc-morphos-ar x $P/libglosswos.a )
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
ppc-morphos-gcc --specs=warpup -O2 -Wall -c $G/glosstest.c -o $K/glosstest.o 2> $K/gt.log
printf "  compile exit %s  errors %s  warnings %s\n" "$?" \
  "$(grep -c 'error:' $K/gt.log)" "$(grep -c 'warning:' $K/gt.log)"
grep -E 'error:|warning:' $K/gt.log | head -6 | sed 's/^/    /'
[ -f $K/glosstest.o ] || exit 1
$LD -s -o $K/glosstest.exe $V/wosstart68k.o $L/startupwos.o $K/glosstest.o \
   -L$P -L$NL -L$L -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
   -y mkdir -y symlink -y link -y rename > $K/l.out 2> $K/l.err
printf "  ld exit %s  size %s  undefined %s\n" "$?" \
  "$(stat -c%s $K/glosstest.exe 2>/dev/null)" "$(grep -c 'undefined reference' $K/l.err)"
grep -m4 'undefined reference' $K/l.err | sed 's/^/    /'
echo "  --- which archive supplied the four ---"
cat $K/l.out $K/l.err 2>/dev/null | grep -E "definition of (mkdir|symlink|link|rename)" | sed 's/^/      /'

echo
echo "##### 5. deliver #####"
if [ -s $K/glosstest.exe ]; then
  cp $K/glosstest.exe /mnt/d/Downloads/glosstest.exe
  printf "  delivered %s bytes, copy matches: %s\n" \
    "$(stat -c%s /mnt/d/Downloads/glosstest.exe)" \
    "$(cmp -s $K/glosstest.exe /mnt/d/Downloads/glosstest.exe && echo yes || echo NO)"
fi
printf "  /gg untouched: installed archive still %s b\n" "$(stat -c%s $NL/libglosswos.a)"
