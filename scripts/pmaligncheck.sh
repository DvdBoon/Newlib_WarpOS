#!/bin/sh
# Two things to settle, both by measurement:
#  1. The 5 "unused parameter 're'" warnings - are they PRE-EXISTING?  Compile
#     the committed version of this very file and count.  I will not claim
#     "pre-existing" from reading line numbers.
#  2. With the NULL guard now in, does it still compile clean and does
#     aligned_alloc still link?
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rl-build
B=/mnt/d/tmp/libgloss-ll-build
R=/mnt/d/tmp/Newlib_WarpOS-git
NL=/gg/ppc-warpos/newlib/lib
L=/gg/ppc-warpos/lib
V=/mnt/d/tmp/wosstart
LD=/home/dennis/bu-ppc-install/bin/ppc-warpos-ld
K=/mnt/d/tmp/pmalign2
P=$K/patchlib
rm -rf $K; mkdir -p $K $P
cd $B || { echo "no build dir"; exit 1; }
INC="-I. -I$S/libgloss -I$NB/targ-include -I$S/newlib/libc/include"

echo "##### 1. warnings BEFORE my change vs AFTER - same file, same flags #####"
( cd $R && git show HEAD:libgloss/mallocglue.c ) > $K/before.c
cp $R/libgloss/mallocglue.c $K/after.c
for t in before after; do
  ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -Wall -Wextra $INC \
    -c $K/$t.c -o $K/$t.o > $K/$t.log 2>&1
  printf "  %-7s %5s b  errors %s  warnings %s   kinds: %s\n" "$t" \
    "$([ -f $K/$t.o ] && stat -c%s $K/$t.o || echo NONE)" \
    "$(grep -c 'error:' $K/$t.log)" "$(grep -c 'warning:' $K/$t.log)" \
    "$(grep -o '\[-W[a-z-]*\]' $K/$t.log | sort -u | tr '\n' ' ')"
done
echo "  --- which lines warn, in each ---"
for t in before after; do
  printf "    %-7s %s\n" "$t" \
    "$(grep -o 'mallocglue\?\.c\?[^:]*:[0-9]*:[0-9]*: warning' $K/$t.log \
       | grep -oE ':[0-9]+:[0-9]+:' | tr '\n' ' ')"
  grep 'warning:' $K/$t.log | sed "s|.*/$t.c:||" | cut -c1-58 | sed 's/^/        /'
done

echo
echo "##### 2. the real object, built from the repo file #####"
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable $INC \
  -c $R/libgloss/mallocglue.c -o $K/mallocglue.o > $K/b.log 2>&1
printf "  exit %s  %s b  errors %s  HA=%s LO=%s\n" "$?" \
  "$([ -f $K/mallocglue.o ] && stat -c%s $K/mallocglue.o || echo NONE)" \
  "$(grep -c 'error:' $K/b.log)" \
  "$(ppc-morphos-readelf -r $K/mallocglue.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $K/mallocglue.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
printf "  defines: %s\n" \
  "$(ppc-morphos-nm --defined-only $K/mallocglue.o 2>/dev/null | awk '{print $3}' | sort | tr '\n' ' ')"

echo
echo "##### 3. the EINVAL guard must be in the code, not just the source #####"
printf "  immediate 22 (EINVAL) present: %s   12 (ENOMEM) present: %s\n" \
  "$(ppc-morphos-objdump -d $K/mallocglue.o 2>/dev/null | grep -cE ',22$')" \
  "$(ppc-morphos-objdump -d $K/mallocglue.o 2>/dev/null | grep -cE ',12$')"
echo "  --- every immediate in posix_memalign's body ---"
ppc-morphos-objdump -d $K/mallocglue.o 2>/dev/null \
  | sed -n '/<posix_memalign>:/,/^$/p' | sed 's/^/      /'

echo
echo "##### 4. link again with the guard in #####"
cp $NL/libglosswos.a $K/patched.a
( cd $K && ppc-morphos-ar r patched.a mallocglue.o ) 2>&1 | sed 's|^|    |'
ppc-morphos-ranlib $K/patched.a
cp $K/patched.a $P/libglosswos.a
ppc-morphos-strip --strip-debug $P/libglosswos.a 2>/dev/null
ppc-morphos-ranlib $P/libglosswos.a
{ echo '#include <stdlib.h>'
  echo 'volatile void *sink;'
  echo 'int main(void){ void*p=aligned_alloc(16,64); sink=p; return 0; }'; } > $K/aa.c
ppc-morphos-gcc --specs=warpup -O0 -c $K/aa.c -o $K/aa.o 2>/dev/null
for mode in installed patched; do
  [ $mode = patched ] && first="-L$P" || first=""
  $LD -s -o $K/$mode.exe $V/wosstart68k.o $L/startupwos.o $K/aa.o \
     $first -L$NL -L$L -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
     > /dev/null 2> $K/$mode.ld
  if [ -f $K/$mode.exe ] && [ "$(grep -c 'undefined reference' $K/$mode.ld)" = 0 ]; then
    printf "  %-10s LINKS %s b\n" "$mode" "$(stat -c%s $K/$mode.exe)"
  else
    printf "  %-10s FAILS: %s\n" "$mode" \
      "$(grep -o "undefined reference to \`[^']*'" $K/$mode.ld | sed "s/undefined reference to .//;s/.$//" | sort -u | tr '\n' ' ')"
  fi
done
printf "  /gg untouched: %s b\n" "$(stat -c%s $NL/libglosswos.a)"
