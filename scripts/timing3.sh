#!/bin/sh
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
R=/mnt/d/tmp/Newlib_WarpOS-git/newlib
B=/mnt/d/tmp/newlib-rl-build/libc
P=/mnt/d/tmp/lockpatch
NL=/gg/ppc-warpos/newlib/lib
L=/gg/ppc-warpos/lib
V=/mnt/d/tmp/wosstart
G=/mnt/d/tmp/gcctest
LD=/home/dennis/bu-ppc-install/bin/ppc-warpos-ld
T=/mnt/d/tmp/timing
rm -rf $T; mkdir -p $T

DEFS='-DPACKAGE_NAME="newlib" -DPACKAGE_TARNAME="newlib" -DPACKAGE_VERSION="3.2.0" -DPACKAGE_BUGREPORT="" -DPACKAGE_URL=""'
BASE='-fno-builtin -DMISSING_SYSCALL_NAMES -DHAVE_INIT_FINI --specs=warpup -O2 -mrelocatable -DMALLOC_PROVIDED'

echo "##### 1. printf.c variant with the write_sem Obtain/Release removed #####"
grep -v "^  ObtainSemaphorePPC(&write_sem);$" $R/stdio/printf.c \
  | grep -v "^  ReleaseSemaphorePPC(&write_sem);$" > $T/printf_nosem.c
printf "  original %s lines -> variant %s lines (removed %s)\n" \
  "$(grep -c '' $R/stdio/printf.c)" "$(grep -c '' $T/printf_nosem.c)" \
  "$(( $(grep -c '' $R/stdio/printf.c) - $(grep -c '' $T/printf_nosem.c) ))"
echo "  remaining Obtain/Release in the variant: $(grep -c 'SemaphorePPC' $T/printf_nosem.c)"
grep -n "SemaphorePPC" $T/printf_nosem.c | sed 's/^/    /'

( cd $B/stdio && ppc-morphos-gcc $DEFS -I$R/stdio -I. -I$S/newlib/libc/stdio $BASE \
    -D_RETARGETABLE_LOCKING -Wall -Wextra -c $T/printf_nosem.c -o $T/lib_a-printf.o ) > $T/pn.log 2>&1
printf "  compile exit %s  %s b  errors %s  warnings %s\n" "$?" \
  "$([ -f $T/lib_a-printf.o ] && stat -c%s $T/lib_a-printf.o || echo NONE)" \
  "$(grep -c 'error:' $T/pn.log)" "$(grep -c 'warning:' $T/pn.log)"
grep -E 'error:|warning:' $T/pn.log | head -4 | sed 's/^/    /'
[ -f $T/lib_a-printf.o ] || exit 1

echo
echo "##### 2. third archive = lockpatch + the nosem printf #####"
mkdir -p $T/nosemlib
cp $P/libcwos.a $T/nosemlib/libcwos.a
cp $P/libglosswos.a $T/nosemlib/libglosswos.a
( cd $T && ppc-morphos-ar r $T/nosemlib/libcwos.a lib_a-printf.o ) 2>&1 | sed 's/^/    /'
ppc-morphos-ranlib $T/nosemlib/libcwos.a
printf "  %s b, %s members\n" "$(stat -c%s $T/nosemlib/libcwos.a)" "$(ppc-morphos-ar t $T/nosemlib/libcwos.a | wc -l)"

echo
echo "##### 3. compile the timing probe once #####"
ppc-morphos-gcc --specs=warpup -O2 -Wall -Wextra -c $G/locktime.c -o $T/locktime.o 2> $T/lt.log
printf "  compile exit %s  %s b  errors %s  warnings %s\n" "$?" \
  "$([ -f $T/locktime.o ] && stat -c%s $T/locktime.o || echo NONE)" \
  "$(grep -c 'error:' $T/lt.log)" "$(grep -c 'warning:' $T/lt.log)"
grep -E 'error:|warning:' $T/lt.log | head -6 | sed 's/^/    /'
[ -f $T/locktime.o ] || exit 1

echo
echo "##### 4. link the same object three ways #####"
link() {
  name=$1; shift
  $LD -s -o $T/$name $V/wosstart68k.o $L/startupwos.o $T/locktime.o \
     "$@" -L$NL -L$L -lgccwos -lm -lglosswos -lcwos -lglosswos -lgccwos $L/end.o 2> $T/$name.err
  printf "  %-22s ld exit %s  %s b  undefined %s\n" "$name" "$?" \
    "$(stat -c%s $T/$name 2>/dev/null)" "$(grep -c 'undefined reference' $T/$name.err)"
  grep -m3 'undefined reference' $T/$name.err | sed 's/^/      /'
}
link locktime_off.exe
link locktime_on.exe    -L$P
link locktime_nosem.exe -L$T/nosemlib

echo
echo "##### 5. deliver #####"
for f in locktime_off.exe locktime_on.exe locktime_nosem.exe; do
  [ -s $T/$f ] && cp $T/$f /mnt/d/Downloads/$f && printf "  %-22s %s b\n" "$f" "$(stat -c%s /mnt/d/Downloads/$f)"
done
printf "  /gg untouched: libcwos.a %s b, libglosswos.a %s b\n" \
  "$(stat -c%s $NL/libcwos.a)" "$(stat -c%s $NL/libglosswos.a)"
echo "DONE"
