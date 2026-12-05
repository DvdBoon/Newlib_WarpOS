#!/bin/sh
# Rebuild setenv_r.o with the two-scope DeleteVar fix, patch a COPY of
# libcwos.a, and link gvar2test against it.  /gg is not touched: installing
# happens only after a hardware pass.
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
B=/mnt/d/tmp/newlib-rl-build/libc/stdlib        # rl, NOT ll - retarget locking
R=/mnt/d/tmp/Newlib_WarpOS-git/newlib
NL=/gg/ppc-warpos/newlib/lib
L=/gg/ppc-warpos/lib
V=/mnt/d/tmp/wosstart
G=/mnt/d/tmp/gcctest
LD=/home/dennis/bu-ppc-install/bin/ppc-warpos-ld
K=/mnt/d/tmp/gvar2fix
P=$K/patchlib
rm -rf $K; mkdir -p $K $P

DEFS='-DPACKAGE_NAME="newlib" -DPACKAGE_TARNAME="newlib" -DPACKAGE_VERSION="3.2.0" -DPACKAGE_BUGREPORT="" -DPACKAGE_URL=""'
BASE='-fno-builtin -DMISSING_SYSCALL_NAMES -DHAVE_INIT_FINI --specs=warpup -O2 -mrelocatable -DMALLOC_PROVIDED'

echo "##### 1. rebuild lib_a-setenv_r.o #####"
( cd $B && ppc-morphos-gcc $DEFS -I$R/stdlib -I. -I$S/newlib/libc/stdlib $BASE \
    -Wall -Wextra -c $R/stdlib/setenv_r.c -o $K/lib_a-setenv_r.o ) > $K/b.log 2>&1
printf "  exit %s  %s b  errors %s  warnings %s  HA=%s LO=%s\n" "$?" \
  "$([ -f $K/lib_a-setenv_r.o ] && stat -c%s $K/lib_a-setenv_r.o || echo NONE)" \
  "$(grep -c 'error:' $K/b.log)" "$(grep -c 'warning:' $K/b.log)" \
  "$(ppc-morphos-readelf -r $K/lib_a-setenv_r.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $K/lib_a-setenv_r.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
grep -E 'error:|warning:' $K/b.log | head -6 | sed 's/^/    /'
[ -f $K/lib_a-setenv_r.o ] || { echo "  no object, stopping"; exit 1; }

echo
echo "##### 2. the fix must be VISIBLE in the object #####"
# NOT by counting DeleteVar's LVO immediate: at -O2 gcc loads -912 once and
# reuses it for both calls, so that count cannot see a second call (it measured
# 1 vs 1 for a change that is really there).  The SCOPE FLAGS are the signal,
# because their VALUE changed: the old call passed LV_VAR = 0, the new ones
# pass LV_VAR|GVF_LOCAL_ONLY = 512 and LV_VAR|GVF_GLOBAL_ONLY = 256.
mkdir -p $K/old && ( cd $K/old && ppc-morphos-ar x $NL/libcwos.a lib_a-setenv_r.o )
echo "  --- every immediate load in each object, for comparison ---"
for tag in old new; do
  [ $tag = old ] && f=$K/old/lib_a-setenv_r.o || f=$K/lib_a-setenv_r.o
  printf "    %-4s %s\n" "$tag" \
    "$(ppc-morphos-objdump -d $f 2>/dev/null \
       | grep -oE 'li +r[0-9]+,-?[0-9]+' | grep -oE '\-?[0-9]+$' \
       | sort -n | uniq -c | tr -s ' ' | paste -sd' ' -)"
done
bad=0
for pair in "512:GVF_LOCAL_ONLY" "256:GVF_GLOBAL_ONLY"; do
  val=${pair%%:*}; nm=${pair##*:}
  o=$(ppc-morphos-objdump -d $K/old/lib_a-setenv_r.o 2>/dev/null | grep -cE ",$val\$")
  n=$(ppc-morphos-objdump -d $K/lib_a-setenv_r.o     2>/dev/null | grep -cE ",$val\$")
  printf "  %-18s (%s): installed %s  new %s" "$nm" "$val" "$o" "$n"
  if [ "$n" -ge 1 ] && [ "$o" = 0 ]; then echo "   OK"; else echo "   MISMATCH"; bad=1; fi
done
printf "  object size: installed member %s b (stripped)   new %s b (unstripped)\n" \
  "$(stat -c%s $K/old/lib_a-setenv_r.o)" "$(stat -c%s $K/lib_a-setenv_r.o)"
[ $bad = 0 ] || { echo "  the fix is not visible in the code, stopping"; exit 1; }

echo
echo "##### 3. patch a COPY of libcwos.a #####"
cp $NL/libcwos.a $K/patched.a
( cd $K && ppc-morphos-ar r patched.a lib_a-setenv_r.o ) 2>&1 | sed 's|^|    |'
ppc-morphos-ranlib $K/patched.a
cp $K/patched.a $P/libcwos.a
ppc-morphos-strip --strip-debug $P/libcwos.a 2> $K/strip.err
ppc-morphos-ranlib $P/libcwos.a
printf "  installed %s b -> patched %s b   members %s -> %s\n" \
  "$(stat -c%s $NL/libcwos.a)" "$(stat -c%s $P/libcwos.a)" \
  "$(ppc-morphos-ar t $NL/libcwos.a | wc -l)" "$(ppc-morphos-ar t $P/libcwos.a | wc -l)"
[ -s $K/strip.err ] && sed 's/^/    strip: /' $K/strip.err

echo "  --- which members differ from the installed archive (must be exactly 1) ---"
rm -rf $K/a_i $K/a_n; mkdir -p $K/a_i $K/a_n
( cd $K/a_i && ppc-morphos-ar x $NL/libcwos.a )
( cd $K/a_n && ppc-morphos-ar x $P/libcwos.a )
d=0; : > $K/which.txt
for f in $K/a_i/*.o; do
  m=$(basename $f)
  if [ -f "$K/a_n/$m" ]; then cmp -s "$f" "$K/a_n/$m" || { d=$((d+1)); echo "$m" >> $K/which.txt; }
  else echo "MISSING $m" >> $K/which.txt; d=$((d+1)); fi
done
printf "  differing: %s of %s\n" "$d" "$(ls -1 $K/a_i/*.o | wc -l)"
sed 's/^/      /' $K/which.txt

echo
echo "##### 4. compile the probe #####"
ppc-morphos-gcc --specs=warpup -O2 -Wall -Wextra -c $G/gvar2test.c -o $K/gvar2test.o 2> $K/p.log
printf "  exit %s  errors %s  warnings %s\n" "$?" \
  "$(grep -c 'error:' $K/p.log)" "$(grep -c 'warning:' $K/p.log)"
grep -E 'error:|warning:' $K/p.log | head -8 | sed 's/^/    /'
[ -f $K/gvar2test.o ] || exit 1

echo "  --- probe call sites at -O0, predicted SetVar 1 GetVar 1 DeleteVar 3 ---"
ppc-morphos-gcc --specs=warpup -O0 -c $G/gvar2test.c -o $K/p_O0.o 2>/dev/null
D=$(ppc-morphos-objdump -d $K/p_O0.o 2>/dev/null)
bad=0
for pair in "900:SetVar:1" "906:GetVar:1" "912:DeleteVar:3"; do
  num=$(echo $pair | cut -d: -f1); nm=$(echo $pair | cut -d: -f2); ex=$(echo $pair | cut -d: -f3)
  c=$(printf '%s\n' "$D" | grep -cE ",-$num\b")
  [ "$c" = "$ex" ] && v=OK || { v=MISMATCH; bad=1; }
  printf "      %-10s measured %s  predicted %s  %s\n" "$nm" "$c" "$ex" "$v"
done
[ $bad = 0 ] || { echo "  probe call-site count wrong, stopping"; exit 1; }

echo
echo "##### 5. link TWICE - patched and control - and require them to DIFFER #####"
$LD -s -o $K/gvar2test.exe $V/wosstart68k.o $L/startupwos.o $K/gvar2test.o \
   -L$P -L$NL -L$L -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
   -y _unsetenv_r -y _setenv_r > $K/l.out 2> $K/l.err
printf "  patched: ld exit %s  %s b  undefined %s\n" "$?" \
  "$(stat -c%s $K/gvar2test.exe 2>/dev/null)" "$(grep -c 'undefined reference' $K/l.err)"
grep -m5 'undefined reference' $K/l.err | sed 's/^/    /'
echo "  --- supplier of each symbol (patchlib = the fix is in) ---"
cat $K/l.out $K/l.err 2>/dev/null | grep -E "definition of (_unsetenv_r|_setenv_r)" \
  | sed 's/^/      /'

$LD -s -o $K/control.exe $V/wosstart68k.o $L/startupwos.o $K/gvar2test.o \
   -L$NL -L$L -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
   > /dev/null 2>&1
printf "  control: %s b\n" "$(stat -c%s $K/control.exe 2>/dev/null)"
if cmp -s $K/gvar2test.exe $K/control.exe; then
  echo "  IDENTICAL - the patched archive was NOT used.  NOT delivering."
  exit 1
else
  echo "  DIFFER - the delivered binary really contains the fix"
fi

echo
echo "##### 6. deliver #####"
cp $K/gvar2test.exe /mnt/d/Downloads/gvar2test.exe
printf "  delivered %s b, copy matches: %s\n" \
  "$(stat -c%s /mnt/d/Downloads/gvar2test.exe)" \
  "$(cmp -s $K/gvar2test.exe /mnt/d/Downloads/gvar2test.exe && echo yes || echo NO)"
printf "  /gg untouched: installed libcwos.a still %s b\n" "$(stat -c%s $NL/libcwos.a)"
file $K/gvar2test.exe
