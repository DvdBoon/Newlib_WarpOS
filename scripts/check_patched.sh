#!/bin/sh
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
B=/mnt/d/tmp/newlib-rel-build
T=/mnt/d/tmp/patchtest
mkdir -p $T

echo "##### what printf.c looks like now #####"
sed -n '84,95p' $S/newlib/libc/stdio/printf.c

echo
echo "##### compile printf.c with -mrelocatable #####"
ppc-morphos-gcc -I$B/targ-include -I$S/newlib/libc/include \
  -I$S/newlib/libc/stdio -fno-builtin -DMISSING_SYSCALL_NAMES -DHAVE_INIT_FINI \
  --specs=warpup -O2 -mrelocatable -c -o $T/printf.o \
  $S/newlib/libc/stdio/printf.c 2>$T/printf.err
echo "gcc exit: $?"
echo "--- diagnostics ---"
head -6 $T/printf.err

echo
echo "##### did it define printf, and what relocations? #####"
if [ -f $T/printf.o ]; then
  ppc-morphos-nm $T/printf.o 2>/dev/null | grep -E " T (printf|_printf_r)$"
  echo "--- relocation types ---"
  ppc-morphos-readelf -r $T/printf.o 2>/dev/null | awk '/^0/{print $3}' | sort | uniq -c
  echo "--- the .init / .fini entries ---"
  ppc-morphos-readelf -r $T/printf.o 2>/dev/null | grep -A3 "rela.init\|rela.fini"
fi

echo
echo "##### and one libgloss file, which is at file scope #####"
ppc-morphos-gcc -I$B/targ-include -I$S/newlib/libc/include \
  -I$S/libgloss/warpos -I/gg/ppc-warpos/newlib/include \
  --specs=warpup -O2 -mrelocatable -c -o $T/times.o \
  $S/libgloss/warpos/times.c 2>$T/times.err
echo "times.c exit: $?"
head -4 $T/times.err
