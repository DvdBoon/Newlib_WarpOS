#!/bin/sh
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/gcc9src/sdk-source/gcc9
G=/gg/lib/gcc-lib/ppc-morphos/9.2.0

echo "##### does the installed gcc ship the headers libgcc2.c needs? #####"
for h in tconfig.h tm.h coretypes.h libgcc2.h tsystem.h auto-host.h; do
  f=$(find $G -name "$h" 2>/dev/null | head -1)
  printf "  %-14s %s\n" "$h" "${f:-missing}"
done

echo
echo "##### unpack + patch gcc-9.2.0 (once) #####"
if [ -f $S/gcc-9.2.0/.sources-stamp ]; then
  echo "  already unpacked"
else
  cd $S && tar -xf gcc-9.2.0.tar.xz && \
    (cd gcc-9.2.0 && patch -p1 -s < ../gcc-9-morphos.diff) && \
    touch gcc-9.2.0/.sources-stamp && echo "  unpacked and patched"
fi
ls -d $S/gcc-9.2.0/libgcc 2>/dev/null

echo
echo "##### first attempt: one failing member, _fixdfdi, from libgcc2.c #####"
B=/mnt/d/tmp/libgcc-rel-build; rm -rf $B; mkdir -p $B; cd $B
L=$S/gcc-9.2.0/libgcc
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable \
  -DIN_LIBGCC2 -D__GCC_FLOAT_NOT_NEEDED -DL_fixdfdi \
  -I$L -I$S/gcc-9.2.0/gcc -I$S/gcc-9.2.0/include \
  -c $L/libgcc2.c -o $B/_fixdfdi.o 2>$B/err.txt
echo "  exit=$?"
head -12 $B/err.txt
