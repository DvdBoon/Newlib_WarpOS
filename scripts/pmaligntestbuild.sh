#!/bin/sh
# Build pmaligntest against a PATCHED libglosswos.a and deliver it.
# /gg is untouched; installing waits on his run.
#
# The with/without check here is stronger than a byte difference: without the
# patched -L the probe CANNOT link at all, because posix_memalign is the thing
# being added.  So the control is a link failure, not a different binary.
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rl-build
B=/mnt/d/tmp/libgloss-ll-build
R=/mnt/d/tmp/Newlib_WarpOS-git/libgloss
G=/mnt/d/tmp/gcctest
NL=/gg/ppc-warpos/newlib/lib
L=/gg/ppc-warpos/lib
V=/mnt/d/tmp/wosstart
LD=/home/dennis/bu-ppc-install/bin/ppc-warpos-ld
K=/mnt/d/tmp/pmalignprobe
P=$K/patchlib
rm -rf $K; mkdir -p $K $P
INC="-I. -I$S/libgloss -I$NB/targ-include -I$S/newlib/libc/include"

echo "##### 1. the library object #####"
( cd $B && ppc-morphos-gcc --specs=warpup -O2 -mrelocatable $INC \
    -c $R/mallocglue.c -o $K/mallocglue.o ) > $K/lib.log 2>&1
( cd $B && ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -Wall -Wextra $INC \
    -c $R/mallocglue.c -o $K/lib.warn.o ) > $K/lib.warn.log 2>&1
printf "  mallocglue.o %s b  errors %s  warnings %s (5 pre-existing -Wunused-parameter)  HA=%s LO=%s\n" \
  "$([ -f $K/mallocglue.o ] && stat -c%s $K/mallocglue.o || echo NONE)" \
  "$(grep -c 'error:' $K/lib.log)" "$(grep -c 'warning:' $K/lib.warn.log)" \
  "$(ppc-morphos-readelf -r $K/mallocglue.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $K/mallocglue.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
[ -f $K/mallocglue.o ] || { echo "  no object, stopping"; exit 1; }
printf "  defines posix_memalign: %s\n" \
  "$(ppc-morphos-nm --defined-only $K/mallocglue.o | grep -c ' T posix_memalign$')"

echo
echo "##### 2. patch a COPY of libglosswos.a #####"
cp $NL/libglosswos.a $K/patched.a
( cd $K && ppc-morphos-ar r patched.a mallocglue.o ) 2>&1 | sed 's|^|    |'
ppc-morphos-ranlib $K/patched.a
cp $K/patched.a $P/libglosswos.a
ppc-morphos-strip --strip-debug $P/libglosswos.a 2> $K/strip.err
ppc-morphos-ranlib $P/libglosswos.a
printf "  installed %s b / %s members -> patched %s b / %s members   HA=%s LO=%s\n" \
  "$(stat -c%s $NL/libglosswos.a)" "$(ppc-morphos-ar t $NL/libglosswos.a | wc -l)" \
  "$(stat -c%s $P/libglosswos.a)" "$(ppc-morphos-ar t $P/libglosswos.a | wc -l)" \
  "$(ppc-morphos-objdump -r $P/libglosswos.a 2>/dev/null | grep -c ADDR16_HA)" \
  "$(ppc-morphos-objdump -r $P/libglosswos.a 2>/dev/null | grep -c ADDR16_LO)"
[ -s $K/strip.err ] && sed 's/^/    strip: /' $K/strip.err
echo "  --- members differing from the installed archive (must be exactly 1) ---"
rm -rf $K/a_i $K/a_n; mkdir -p $K/a_i $K/a_n
( cd $K/a_i && ppc-morphos-ar x $NL/libglosswos.a )
( cd $K/a_n && ppc-morphos-ar x $P/libglosswos.a )
d=0; : > $K/which.txt
for f in $K/a_i/*.o; do
  m=$(basename $f)
  if [ -f "$K/a_n/$m" ]; then cmp -s "$f" "$K/a_n/$m" || { d=$((d+1)); echo "$m" >> $K/which.txt; }
  else echo "MISSING $m" >> $K/which.txt; d=$((d+1)); fi
done
printf "  differing: %s of %s\n" "$d" "$(ls -1 $K/a_i/*.o | wc -l)"
sed 's/^/      /' $K/which.txt

echo
echo "##### 3. compile the probe, warnings must be zero #####"
ppc-morphos-gcc --specs=warpup -O2 -Wall -Wextra -c $G/pmaligntest.c \
  -o $K/pmaligntest.o > $K/p.log 2>&1
printf "  exit %s  %s b  errors %s  warnings %s  HA=%s LO=%s\n" "$?" \
  "$([ -f $K/pmaligntest.o ] && stat -c%s $K/pmaligntest.o || echo NONE)" \
  "$(grep -c 'error:' $K/p.log)" "$(grep -c 'warning:' $K/p.log)" \
  "$(ppc-morphos-readelf -r $K/pmaligntest.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $K/pmaligntest.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
grep -E 'error:|warning:' $K/p.log | head -8 | sed 's/^/    /'
[ -f $K/pmaligntest.o ] || exit 1

echo "  --- the calls must SURVIVE -O2, or the probe tests nothing ---"
U=$(ppc-morphos-nm --undefined-only $K/pmaligntest.o | awk '{print $NF}' | sort -u)
bad=0
for s in aligned_alloc posix_memalign memalign free; do
  if printf '%s\n' "$U" | grep -qx "$s"; then v=present; else v=GONE; bad=1; fi
  printf "      %-16s %s\n" "$s" "$v"
done
[ $bad = 0 ] || { echo "  a call was optimised away - NOT delivering"; exit 1; }

echo
echo "##### 4. link: control must FAIL, patched must LINK #####"
for mode in control patched; do
  [ $mode = patched ] && first="-L$P" || first=""
  $LD -s -o $K/$mode.exe $V/wosstart68k.o $L/startupwos.o $K/pmaligntest.o \
     $first -L$NL -L$L -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
     -y posix_memalign -y aligned_alloc > $K/$mode.out 2> $K/$mode.err
  n=$(grep -c 'undefined reference' $K/$mode.err)
  if [ -f $K/$mode.exe ] && [ "$n" = 0 ]; then
    printf "  %-8s LINKS %s b\n" "$mode" "$(stat -c%s $K/$mode.exe)"
  else
    printf "  %-8s FAILS: %s\n" "$mode" \
      "$(grep -o "undefined reference to \`[^']*'" $K/$mode.err \
         | sed "s/undefined reference to .//;s/.$//" | sort -u | tr '\n' ' ')"
  fi
done
echo "  --- suppliers in the patched link ---"
cat $K/patched.out $K/patched.err 2>/dev/null | grep 'definition of' | sed 's/^/      /'
if [ ! -f $K/patched.exe ]; then echo "  patched link failed, stopping"; exit 1; fi
if [ -f $K/control.exe ] && [ "$(grep -c 'undefined reference' $K/control.err)" = 0 ]; then
  echo "  CONTROL LINKED TOO - posix_memalign is already somewhere, investigate"
  exit 1
fi

echo
echo "##### 5. deliver #####"
cp $K/patched.exe /mnt/d/Downloads/pmaligntest.exe
printf "  delivered %s b, copy matches: %s\n" \
  "$(stat -c%s /mnt/d/Downloads/pmaligntest.exe)" \
  "$(cmp -s $K/patched.exe /mnt/d/Downloads/pmaligntest.exe && echo yes || echo NO)"
printf "  /gg untouched: libglosswos.a still %s b\n" "$(stat -c%s $NL/libglosswos.a)"
file $K/patched.exe
