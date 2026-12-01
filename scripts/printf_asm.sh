#!/bin/sh
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
B=/mnt/d/tmp/newlib-rel-build

echo "##### the asm in printf.c #####"
grep -n "asm\|__asm" $S/newlib/libc/stdio/printf.c | head -20

echo
echo "##### the WARPUP-conditional part of printf.c #####"
grep -n -B2 -A12 "WARPUP\|WarpOS" $S/newlib/libc/stdio/printf.c | head -40

echo
echo "##### reproduce the failure and show the offending .s lines #####"
cd $B || exit 1
ppc-morphos-gcc -I$B/targ-include -I$S/newlib/libc/include \
  -I$S/newlib/libc/stdio -fno-builtin -DMISSING_SYSCALL_NAMES -DHAVE_INIT_FINI \
  --specs=warpup -O2 -mrelocatable -S \
  -o /tmp/printf_rel.s $S/newlib/libc/stdio/printf.c 2>&1 | head -5
echo "-S exit: $?"
echo "--- lines 1-12 of the generated asm ---"
sed -n '1,12p' /tmp/printf_rel.s 2>/dev/null

echo
echo "##### does it compile WITHOUT -mrelocatable? #####"
ppc-morphos-gcc -I$B/targ-include -I$S/newlib/libc/include \
  -I$S/newlib/libc/stdio -fno-builtin -DMISSING_SYSCALL_NAMES -DHAVE_INIT_FINI \
  --specs=warpup -O2 -c -o /tmp/printf_plain.o $S/newlib/libc/stdio/printf.c 2>&1 | head -3
echo "plain exit: $?"
if [ -f /tmp/printf_plain.o ]; then
  ppc-morphos-readelf -r /tmp/printf_plain.o 2>/dev/null | awk '/^0/{print $3}' | sort | uniq -c
fi
