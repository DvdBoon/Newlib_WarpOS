#!/bin/sh
export PATH=/gg/bin:$PATH
G=/mnt/d/tmp/Newlib_WarpOS-git
O=/mnt/d/tmp/hellotest

echo "##### inline asm in startupwos.c #####"
grep -n "asm\|__asm" $G/startup/startupwos.c

echo
echo "##### generate the .s and show lines 1-30 #####"
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -S \
  -o $O/startupwos.s $G/startup/startupwos.c 2>/dev/null
sed -n '1,30p' $O/startupwos.s 2>/dev/null | cat -n

echo
echo "##### does it compile WITHOUT -mrelocatable? #####"
ppc-morphos-gcc --specs=warpup -O2 -c $G/startup/startupwos.c -o $O/su_plain.o 2>&1 | grep -E "Error|error" | head -3
echo "exit: $?"
if [ -f $O/su_plain.o ]; then
  printf "plain build: HA=%s LO=%s  %s bytes\n" \
    "$(ppc-morphos-readelf -r $O/su_plain.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
    "$(ppc-morphos-readelf -r $O/su_plain.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)" \
    "$(stat -c%s $O/su_plain.o)"
  echo "--- symbols it defines ---"
  ppc-morphos-nm $O/su_plain.o 2>/dev/null | grep -E " T " | head -8
fi
