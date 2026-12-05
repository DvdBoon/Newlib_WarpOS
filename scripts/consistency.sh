#!/bin/sh
export PATH=/gg/bin:$PATH
G=/mnt/d/tmp/Newlib_WarpOS-git
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0/newlib/libc
B=/mnt/d/tmp/newlib-rl-build/libc
NL=/gg/ppc-warpos/newlib/lib
L=/gg/ppc-warpos/lib
V=/mnt/d/tmp/wosstart
H=/gg/ppc-warpos/newlib/include/newlib.h
LD=/home/dennis/bu-ppc-install/bin/ppc-warpos-ld
K=/mnt/d/tmp/consist
rm -rf $K; mkdir -p $K

DEFS='-DPACKAGE_NAME="newlib" -DPACKAGE_TARNAME="newlib" -DPACKAGE_VERSION="3.2.0" -DPACKAGE_BUGREPORT="" -DPACKAGE_URL=""'
BASE='-fno-builtin -DMISSING_SYSCALL_NAMES -DHAVE_INIT_FINI --specs=warpup -O2 -mrelocatable -DMALLOC_PROVIDED'

echo "##### 1. newlib.h:21 #####"
cp --update=none $H $H.pre-iolonglong-20261130
echo "  before: $(sed -n 21p $H)"
sed -i '21s|.*|#define _WANT_IO_LONG_LONG 1|' $H
echo "  after : $(sed -n 21p $H)"
echo "  installed header:" ; grep -n "_WANT_IO_LONG_LONG\|_RETARGETABLE_LOCKING" $H | sed 's/^/    /'
echo "  rl-build header: " ; grep -n "_WANT_IO_LONG_LONG\|_RETARGETABLE_LOCKING" /mnt/d/tmp/newlib-rl-build/newlib.h | sed 's/^/    /'

echo
echo "##### 2. sync printf.c and rebuild #####"
cp $G/newlib/stdio/printf.c $S/stdio/printf.c
echo "  source tree printf.c: $(grep -c '' $S/stdio/printf.c) lines, WARPUP refs $(grep -c WARPUP $S/stdio/printf.c)"
( cd $B/stdio && ppc-morphos-gcc $DEFS -I$G/newlib/stdio -I. -I$S/stdio $BASE -Wall -Wextra \
    -c $S/stdio/printf.c -o $K/lib_a-printf.o ) > $K/p.log 2>&1
printf "  compile exit %s  %s b  errors %s  warnings %s  HA=%s LO=%s\n" "$?" \
  "$([ -f $K/lib_a-printf.o ] && stat -c%s $K/lib_a-printf.o || echo NONE)" \
  "$(grep -c 'error:' $K/p.log)" "$(grep -c 'warning:' $K/p.log)" \
  "$(ppc-morphos-readelf -r $K/lib_a-printf.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $K/lib_a-printf.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
grep -E 'error:|warning:' $K/p.log | head -4 | sed 's/^/      /'
echo "  imports: $(ppc-morphos-nm --undefined-only $K/lib_a-printf.o | tr -d ' U' | tr '\n' ' ')"

echo
echo "##### 3. install #####"
cp --update=none $NL/libcwos.a     $NL/libcwos.a.pre-consist-20261130
cp --update=none $NL/libglosswos.a $NL/libglosswos.a.pre-consist-20261130
( cd $K && ppc-morphos-ar r $NL/libcwos.a lib_a-printf.o ) 2>&1 | sed 's/^/    /'
ppc-morphos-ar d $NL/libglosswos.a environ.o
for a in $NL/libcwos.a $NL/libglosswos.a; do
  ppc-morphos-ranlib $a; ppc-morphos-strip --strip-debug $a 2>/dev/null; ppc-morphos-ranlib $a
  printf "  %-16s %8s b  %4s members  HA=%s LO=%s\n" "$(basename $a)" "$(stat -c%s $a)" \
    "$(ppc-morphos-ar t $a | wc -l)" \
    "$(ppc-morphos-readelf -r $a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
    "$(ppc-morphos-readelf -r $a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
done

echo
echo "##### 4. verify #####"
for a in $NL/libcwos.a $NL/libglosswos.a; do
  echo "  $(basename $a): environ definitions = $(ppc-morphos-nm --defined-only -A $a 2>/dev/null | grep -cE ' [BDGC] environ$')"
done
echo "  environ.o still a member: $(ppc-morphos-ar t $NL/libglosswos.a | grep -cx environ.o)"
rm -rf $K/chk; mkdir -p $K/chk; ( cd $K/chk && ppc-morphos-ar x $NL/libcwos.a lib_a-printf.o )
echo "  printf.o .init section:"
ppc-morphos-objdump -s -j .init $K/chk/lib_a-printf.o 2>&1 | grep -E "Contents of|section .init" | sed 's/^/    /'
echo "    (nothing above = the priority-140 hook is gone)"

echo
echo "##### 5. relink the three #####"
LIBS="-lgccwos -lm -lglosswos -lcwos -lglosswos -lgccwos"
CXXLIBS="-lstdc++ -lsupc++ -lgccwos -lm -lglosswos -lcwos -lglosswos -lgccwos"
W=/mnt/d/tmp/rebuild3
for t in "hello:$LIBS:hello_warpos.exe" "needgcc:$LIBS:needgcc_warpos.exe" "throwtest:$CXXLIBS:throwtest_warpos.exe"; do
  n=$(echo "$t" | cut -d: -f1); lib=$(echo "$t" | cut -d: -f2); dst=$(echo "$t" | cut -d: -f3)
  $LD -s -o $K/$n.exe $V/wosstart68k.o $L/startupwos.o $W/$n.o -L$NL -L$L $lib $L/end.o 2> $K/$n.err
  rc=$?
  old=$(stat -c%s /mnt/d/Downloads/$dst 2>/dev/null || echo none)
  [ -s $K/$n.exe ] && cp $K/$n.exe /mnt/d/Downloads/$dst
  printf "  %-10s ld=%s  %7s b (was %s)  undefined %s\n" "$n" "$rc" \
    "$(stat -c%s $K/$n.exe 2>/dev/null)" "$old" "$(grep -c 'undefined reference' $K/$n.err)"
  grep -m3 'undefined reference' $K/$n.err | sed 's/^/      /'
done
echo "DONE"
