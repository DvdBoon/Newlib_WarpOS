#!/bin/sh
# Build mallocglue.c with posix_memalign, patch a COPY of libglosswos.a, and
# prove the finding is closed by the SAME instrument that found it: a caller of
# aligned_alloc must go from "undefined reference to posix_memalign" to a
# binary.  Both link forms are used, since an -O2 caller proves nothing.
# /gg is NOT touched here.
#
# Flags copied from D:\tmp\fstatbuild.sh, the recorded libgloss recipe.
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rl-build          # rl, not ll - retargetable locking
B=/mnt/d/tmp/libgloss-ll-build
R=/mnt/d/tmp/Newlib_WarpOS-git/libgloss
NL=/gg/ppc-warpos/newlib/lib
L=/gg/ppc-warpos/lib
V=/mnt/d/tmp/wosstart
LD=/home/dennis/bu-ppc-install/bin/ppc-warpos-ld
K=/mnt/d/tmp/pmalign
P=$K/patchlib
rm -rf $K; mkdir -p $K $P
cd $B || { echo "no build dir $B"; exit 1; }
INC="-I. -I$S/libgloss -I$NB/targ-include -I$S/newlib/libc/include"

echo "##### 1. compile mallocglue.c, warnings must be zero #####"
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable $INC -c $R/mallocglue.c \
  -o $K/mallocglue.o > $K/b.log 2>&1
rc=$?
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -Wall -Wextra $INC \
  -c $R/mallocglue.c -o $K/warn.o > $K/warn.log 2>&1
printf "  exit %s  %s b  errors %s  warnings %s  HA=%s LO=%s\n" "$rc" \
  "$([ -f $K/mallocglue.o ] && stat -c%s $K/mallocglue.o || echo NONE)" \
  "$(grep -c 'error:' $K/b.log)" "$(grep -c 'warning:' $K/warn.log)" \
  "$(ppc-morphos-readelf -r $K/mallocglue.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $K/mallocglue.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
grep -E 'error:|warning:' $K/b.log $K/warn.log | head -8 | sed 's/^/    /'
[ -f $K/mallocglue.o ] || { echo "  no object, stopping"; exit 1; }

echo
echo "##### 2. would a NULL-memptr guard warn?  stdlib.h:288 is __nonnull((1)) #####"
{ echo '#include <stdlib.h>'
  echo 'int t(void **p){ if (p == NULL) return 1; return 0; }'
  echo 'int posix_memalign(void **m, size_t a, size_t s);'
  echo 'int u(void **m){ if (m == NULL) return 22; *m = 0; return 0; }'; } > $K/nn.c
ppc-morphos-gcc --specs=warpup -O2 -Wall -Wextra $INC -c $K/nn.c -o $K/nn.o \
  > $K/nn.log 2>&1
printf "  warnings in the trial: %s\n" "$(grep -c 'warning:' $K/nn.log)"
grep 'warning:' $K/nn.log | head -4 | sed 's/^/    /'
printf "  (zero means the guard can be added without breaking the no-warning rule)\n"

echo
echo "##### 3. symbols: posix_memalign added, nothing lost #####"
mkdir -p $K/old && ( cd $K/old && ppc-morphos-ar x $NL/libglosswos.a mallocglue.o )
for t in old new; do
  [ $t = old ] && f=$K/old/mallocglue.o || f=$K/mallocglue.o
  printf "  %-4s %5s b  T/D/B: %s\n" "$t" "$(stat -c%s $f)" \
    "$(ppc-morphos-nm --defined-only $f 2>/dev/null | awk '{print $3}' | sort | tr '\n' ' ')"
done
printf "  posix_memalign defined in the new object: %s\n" \
  "$(ppc-morphos-nm --defined-only $K/mallocglue.o 2>/dev/null | grep -c ' T posix_memalign$')"
lost=$(comm -23 \
  <(ppc-morphos-nm --defined-only $K/old/mallocglue.o 2>/dev/null | awk '{print $3}' | sort -u) \
  <(ppc-morphos-nm --defined-only $K/mallocglue.o 2>/dev/null | awk '{print $3}' | sort -u))
printf "  symbols LOST: %s\n" "${lost:-none}"
printf "  new undefined refs it needs: %s\n" \
  "$(ppc-morphos-nm --undefined-only $K/mallocglue.o 2>/dev/null | awk '{print $NF}' | tr '\n' ' ')"

echo
echo "##### 4. patch a COPY of libglosswos.a #####"
cp $NL/libglosswos.a $K/patched.a
( cd $K && ppc-morphos-ar r patched.a mallocglue.o ) 2>&1 | sed 's|^|    |'
ppc-morphos-ranlib $K/patched.a
cp $K/patched.a $P/libglosswos.a
ppc-morphos-strip --strip-debug $P/libglosswos.a 2> $K/strip.err
ppc-morphos-ranlib $P/libglosswos.a
printf "  installed %s b / %s members  ->  patched %s b / %s members\n" \
  "$(stat -c%s $NL/libglosswos.a)" "$(ppc-morphos-ar t $NL/libglosswos.a | wc -l)" \
  "$(stat -c%s $P/libglosswos.a)" "$(ppc-morphos-ar t $P/libglosswos.a | wc -l)"
[ -s $K/strip.err ] && sed 's/^/    strip: /' $K/strip.err
printf "  patched HA=%s LO=%s\n" \
  "$(ppc-morphos-objdump -r $P/libglosswos.a 2>/dev/null | grep -c ADDR16_HA)" \
  "$(ppc-morphos-objdump -r $P/libglosswos.a 2>/dev/null | grep -c ADDR16_LO)"

echo
echo "##### 5. THE CHECK: aligned_alloc must go FAILS -> LINKS #####"
{ echo '#include <stdlib.h>'
  echo 'volatile void *sink;'
  echo 'int main(void){ void*p=aligned_alloc(16,64); sink=p; return 0; }'; } > $K/aa.c
ppc-morphos-gcc --specs=warpup -O0 -c $K/aa.c -o $K/aa.o 2>/dev/null
echo 'int main(void){ return 0; }' > $K/empty.c
ppc-morphos-gcc --specs=warpup -O2 -c $K/empty.c -o $K/empty.o 2>/dev/null
try() {  # tag  first-L  object  extra
  tag=$1; firstL=$2; obj=$3; extra=$4
  $LD -s -o $K/$tag.exe $V/wosstart68k.o $L/startupwos.o $obj $extra \
     $firstL -L$NL -L$L -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
     > /dev/null 2> $K/$tag.ld
  if [ -f $K/$tag.exe ] && [ "$(grep -c 'undefined reference' $K/$tag.ld)" = 0 ]; then
    echo "LINKS $(stat -c%s $K/$tag.exe) b"
  else
    echo "FAILS: $(grep -o "undefined reference to \`[^']*'" $K/$tag.ld \
      | sed "s/undefined reference to .//;s/.$//" | sort -u | tr '\n' ' ')"
  fi
}
printf "  -O0 caller, INSTALLED archives : %s\n" "$(try aa_inst '' $K/aa.o '')"
printf "  -O0 caller, PATCHED archive    : %s\n" "$(try aa_patch "-L$P" $K/aa.o '')"
printf "  -u aligned_alloc, INSTALLED    : %s\n" "$(try u_inst '' $K/empty.o '-u aligned_alloc')"
printf "  -u aligned_alloc, PATCHED      : %s\n" "$(try u_patch "-L$P" $K/empty.o '-u aligned_alloc')"
echo "  --- who supplies posix_memalign in the patched link ---"
$LD -s -o $K/y.exe $V/wosstart68k.o $L/startupwos.o $K/aa.o \
   -L$P -L$NL -L$L -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
   -y posix_memalign -y aligned_alloc 2>&1 | grep 'definition of' | sed 's/^/      /'

echo
printf "  /gg untouched: libglosswos.a still %s b\n" "$(stat -c%s $NL/libglosswos.a)"
