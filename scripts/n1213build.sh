#!/bin/sh
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
R=/mnt/d/tmp/Newlib_WarpOS-git/newlib
B=/mnt/d/tmp/newlib-rl-build/libc
NL=/gg/ppc-warpos/newlib/lib
K=/mnt/d/tmp/n1213
rm -rf $K; mkdir -p $K

DEFS='-DPACKAGE_NAME="newlib" -DPACKAGE_TARNAME="newlib" -DPACKAGE_VERSION="3.2.0" -DPACKAGE_BUGREPORT="" -DPACKAGE_URL=""'
BASE='-fno-builtin -DMISSING_SYSCALL_NAMES -DHAVE_INIT_FINI --specs=warpup -O2 -mrelocatable -DMALLOC_PROVIDED'

echo "##### 1. build the two objects #####"
for spec in reent/openr.c stdio/printf.c; do
  d=${spec%%/*}; f=${spec##*/}; b=${f%.c}
  ( cd $B/$d && ppc-morphos-gcc $DEFS -I$R/$d -I. -I$S/newlib/libc/$d $BASE -Wall -Wextra \
      -c $R/$spec -o $K/lib_a-$b.o ) > $K/$b.log 2>&1
  printf "  %-8s exit %s  %6s b  errors %s  warnings %s  HA=%s LO=%s\n" "$b" "$?" \
    "$([ -f $K/lib_a-$b.o ] && stat -c%s $K/lib_a-$b.o || echo NONE)" \
    "$(grep -c 'error:' $K/$b.log)" "$(grep -c 'warning:' $K/$b.log)" \
    "$(ppc-morphos-readelf -r $K/lib_a-$b.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
    "$(ppc-morphos-readelf -r $K/lib_a-$b.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
  grep -E 'error:|warning:' $K/$b.log | head -6 | sed 's/^/      /'
done

echo
echo "##### 2. N12: is the generated CODE unchanged? #####"
rm -rf $K/old; mkdir -p $K/old
( cd $K/old && ppc-morphos-ar x $NL/libcwos.a lib_a-openr.o lib_a-printf.o )
cp $K/lib_a-openr.o  $K/new-openr.o
cp $K/lib_a-printf.o $K/new-printf.o
ppc-morphos-strip --strip-debug $K/new-openr.o $K/new-printf.o
printf "  openr  installed %5s b   new %5s b   byte-identical: %s\n" \
  "$(stat -c%s $K/old/lib_a-openr.o)" "$(stat -c%s $K/new-openr.o)" \
  "$(cmp -s $K/old/lib_a-openr.o $K/new-openr.o && echo YES || echo no)"
echo "  --- .text of each, compared ---"
ppc-morphos-objdump -d -j .text $K/old/lib_a-openr.o 2>/dev/null | sed '1,4d' > $K/old-openr.dis
ppc-morphos-objdump -d -j .text $K/new-openr.o       2>/dev/null | sed '1,4d' > $K/new-openr.dis
if cmp -s $K/old-openr.dis $K/new-openr.dis; then echo "      .text disassembly IDENTICAL - the N12 change emits the same code"
else echo "      .text DIFFERS:"; diff $K/old-openr.dis $K/new-openr.dis | head -20 | sed 's/^/        /'; fi

echo
echo "##### 3. N13: printf.o must now hold MORE semaphore calls #####"
for v in "installed:$K/old/lib_a-printf.o" "new:$K/new-printf.o"; do
  n=${v%%:*}; o=${v##*:}
  printf "  %-10s size %5s b  ObtainSemaphorePPC refs %s  ReleaseSemaphorePPC refs %s\n" "$n" \
    "$(stat -c%s $o)" \
    "$(ppc-morphos-objdump -r $o 2>/dev/null | grep -c ObtainSemaphorePPC)" \
    "$(ppc-morphos-objdump -r $o 2>/dev/null | grep -c ReleaseSemaphorePPC)"
done
echo "  (PowerPCBase-based inline calls may not show as relocations; falling back to a call count)"
for v in "installed:$K/old/lib_a-printf.o" "new:$K/new-printf.o"; do
  n=${v%%:*}; o=${v##*:}
  printf "  %-10s .text bytes %s\n" "$n" "$(ppc-morphos-objdump -h $o 2>/dev/null | awk '/\.text/{print $3}')"
done
