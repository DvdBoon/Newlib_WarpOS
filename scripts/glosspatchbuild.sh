#!/bin/sh
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rl-build
B=/mnt/d/tmp/libgloss-ll-build
NL=/gg/ppc-warpos/newlib/lib
L=/gg/ppc-warpos/lib
V=/mnt/d/tmp/wosstart
G=/mnt/d/tmp/gcctest
LD=/home/dennis/bu-ppc-install/bin/ppc-warpos-ld
K=/mnt/d/tmp/wos-libs/flac/keep
P=$K/patchlib
mkdir -p $K $P

echo "##### 1. compile the patched open.c with the recorded recipe #####"
cd $B || exit 1
INC="-I. -I$S/libgloss -I$NB/targ-include -I$S/newlib/libc/include"
rm -f $K/open.patched.o
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable $INC \
  -c $S/libgloss/warpos/open.c -o $K/open.patched.o > $K/op.log 2>&1
printf "  exit %s   object %s   errors %s   warnings %s\n" "$?" \
  "$([ -f $K/open.patched.o ] && stat -c%s $K/open.patched.o || echo NONE)" \
  "$(grep -c 'error:' $K/op.log)" "$(grep -c 'warning:' $K/op.log)"
grep -E "error:|warning:" $K/op.log | head -8 | sed 's/^/    /'
[ -f $K/open.patched.o ] || exit 1
printf "  HA=%s LO=%s   (old open.o was %s bytes)\n" \
  "$(ppc-morphos-readelf -r $K/open.patched.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $K/open.patched.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)" \
  "$(stat -c%s $B/open.o)"

echo
echo "##### 2. is the new code actually in there? #####"
printf "  'li ...,13' (EACCES) in old open.o : %s\n" \
  "$(ppc-morphos-objdump -d $B/open.o 2>/dev/null | grep -cE 'li[[:space:]]+r[0-9]+,13$')"
printf "  'li ...,13' (EACCES) in new open.o : %s\n" \
  "$(ppc-morphos-objdump -d $K/open.patched.o 2>/dev/null | grep -cE 'li[[:space:]]+r[0-9]+,13$')"
printf "  andi./andis. with 4 in new open.o  : %s\n" \
  "$(ppc-morphos-objdump -d $K/open.patched.o 2>/dev/null | grep -cE 'andi\.[[:space:]]+r[0-9]+,r[0-9]+,4$')"
printf "  text size old %s   new %s\n" \
  "$(ppc-morphos-objdump -h $B/open.o 2>/dev/null | awk '$2==".text"{print strtonum("0x"$3)}')" \
  "$(ppc-morphos-objdump -h $K/open.patched.o 2>/dev/null | awk '$2==".text"{print strtonum("0x"$3)}')"

echo
echo "##### 3. build the patched archive from the ll-build one #####"
cp $B/libglosswos.a $K/patched.a
cp $K/open.patched.o $K/open.o
( cd $K && ppc-morphos-ar r patched.a open.o ) 2>&1 | sed 's/^/    /'
ppc-morphos-ranlib $K/patched.a
rm -f $K/open.o
printf "  patched archive %s b  %s members\n" \
  "$(stat -c%s $K/patched.a)" "$(ppc-morphos-ar t $K/patched.a | wc -l)"
cp $K/patched.a $P/libglosswos.a
ppc-morphos-strip --strip-debug $P/libglosswos.a 2> $K/ps.err
ppc-morphos-ranlib $P/libglosswos.a
printf "  stripped        %s b  %s members  (installed is %s b)\n" \
  "$(stat -c%s $P/libglosswos.a)" "$(ppc-morphos-ar t $P/libglosswos.a | wc -l)" \
  "$(stat -c%s $NL/libglosswos.a)"
[ -s $K/ps.err ] && sed 's/^/    strip: /' $K/ps.err

echo
echo "##### 4. prove exactly one member changed vs the installed archive #####"
rm -rf $K/b_inst $K/b_new; mkdir -p $K/b_inst $K/b_new
( cd $K/b_inst && ppc-morphos-ar x $NL/libglosswos.a )
( cd $K/b_new  && ppc-morphos-ar x $P/libglosswos.a )
same=0; diff=0; miss=0; : > $K/which.txt
for f in $K/b_inst/*.o; do
  m=$(basename $f)
  if [ -f "$K/b_new/$m" ]; then
    if cmp -s "$f" "$K/b_new/$m"; then same=$((same+1)); else diff=$((diff+1)); echo "$m" >> $K/which.txt; fi
  else miss=$((miss+1)); echo "MISSING $m" >> $K/which.txt; fi
done
printf "  different %s   missing %s   of %s members\n" "$diff" "$miss" \
  "$(ls -1 $K/b_inst/*.o | wc -l)"
echo "  --- which differ ---"; cat $K/which.txt | sed 's/^/      /'

echo
echo "##### 5. link protest against the PATCHED archive, nothing installed yet #####"
rm -f $K/protest2.exe
$LD -s -o $K/protest2.exe $V/wosstart68k.o $L/startupwos.o $G/protest.o \
   -L$P -L$NL -L$L -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
   -y open > $K/l.out 2> $K/l.err
printf "  ld exit %s  size %s  undefined %s\n" "$?" \
  "$(stat -c%s $K/protest2.exe 2>/dev/null)" "$(grep -c 'undefined reference' $K/l.err)"
echo "  --- which archive supplied open ---"
cat $K/l.out $K/l.err 2>/dev/null | grep "definition of open" | sed 's/^/      /'

echo
echo "##### 6. deliver #####"
if [ -s $K/protest2.exe ]; then
  cp $K/protest2.exe /mnt/d/Downloads/protest_patched.exe
  printf "  delivered %s bytes, copy matches: %s\n" \
    "$(stat -c%s /mnt/d/Downloads/protest_patched.exe)" \
    "$(cmp -s $K/protest2.exe /mnt/d/Downloads/protest_patched.exe && echo yes || echo NO)"
fi
printf "  /gg untouched: installed archive still %s b\n" "$(stat -c%s $NL/libglosswos.a)"
