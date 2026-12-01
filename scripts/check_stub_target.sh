#!/bin/sh
export PATH=/gg/bin:$PATH
V=/mnt/d/tmp/wosstart
G=/mnt/d/tmp/Newlib_WarpOS-git
O=/mnt/d/tmp/hellotest

echo "##### what does the 68k stub reference? #####"
grep -nE "xref|PP_CODE|__start|_start|ppc_startup" $V/wosstart68k.s | head -12

echo
echo "##### is _start global or local in startupwos.o? #####"
ppc-morphos-nm $O/startupwos.o 2>/dev/null | grep -E " [Tt] _start$"
echo "--- what the asm block declares globl ---"
grep -n "globl" $G/startup/startupwos.c

echo
echo "##### does __start store savedlr/savedsp at all? #####"
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -S -o /tmp/ck.s $G/startup/startupwos.c 2>/dev/null
echo "--- the stores to __SaveLR / __SaveSP ---"
grep -n -B2 -A2 "__SaveLR\|__SaveSP" /tmp/ck.s | head -20

echo
echo "##### which symbol did the link resolve for the stub's reloc? #####"
grep -nE "Symbol for this reloc|reloc address=" $O/h2.trace | head -6
