#!/bin/sh
export PATH=/gg/bin:$PATH
SRC=/mnt/d/tmp/gcc9src/sdk-source/gcc9/gcc-9.2.0/libgcc/config/rs6000
O=/mnt/d/tmp/gthrfix
WL=/gg/ppc-warpos/lib

echo "##### 1. apply #####"
python3 -I /mnt/d/tmp/patch_timeout.py || exit 1

echo
echo "##### 2. the diff #####"
diff -u $SRC/gthr-morphos.c.pre-timeout $SRC/gthr-morphos.c | sed 's/^/  /'

echo
echo "##### 3. compile it #####"
mkdir -p $O/fixed
cp $SRC/gthr-morphos.c $SRC/gthr-morphos.h $SRC/gthr-amigaos-asserts.h $O/fixed/
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable \
  -I$O/fixed -I/gg/os-include -I/gg/ppc-warpos/newlib/include \
  -c $O/fixed/gthr-morphos.c -o $O/fixed/gthr-morphos.o > $O/fixed/c.log 2>&1
echo "  compile exit: $?   errors: $(grep -c 'error:' $O/fixed/c.log)"
grep -E "error:|warning:" $O/fixed/c.log | head -8 | sed 's/^/    /'
printf "  object: %s bytes  HA=%s LO=%s\n" "$(stat -c%s $O/fixed/gthr-morphos.o 2>/dev/null)" \
  "$(ppc-morphos-readelf -r $O/fixed/gthr-morphos.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $O/fixed/gthr-morphos.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
echo "  new externals it needs:"
ppc-morphos-nm $O/fixed/gthr-morphos.o 2>/dev/null | grep ' U ' | awk '{print $2}' | tr '\n' ' '
echo
