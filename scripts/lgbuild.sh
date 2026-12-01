#!/bin/sh
export PATH=/gg/bin:$PATH
L=/mnt/d/tmp/gcc9src/sdk-source/gcc9/gcc-9.2.0/libgcc
B=/mnt/d/tmp/libgcc-rel-build
mkdir -p $B
cd $B || exit 1

echo "##### configure, same recipe as newlib #####"
$L/configure --host=ppc-morphos \
  CC=ppc-morphos-gcc \
  CFLAGS='--specs=warpup -O2 -mrelocatable' \
  LDFLAGS='--specs=warpup' CPPFLAGS='--specs=warpup' > $B/conf.log 2>&1
echo "  configure exit: $?"
tail -6 $B/conf.log | sed 's/^/    /'

if [ ! -f $B/Makefile ]; then
  echo "  no Makefile produced - stopping here"
  exit 0
fi

echo
echo "##### make #####"
make -k -j"$(nproc)" > $B/make.log 2>&1
echo "  make exit: $?   Error lines: $(grep -c 'Error [0-9]' $B/make.log)"
grep -E "fatal error|No such file|Error [0-9]" $B/make.log | head -8 | sed 's/^/    /'

echo
echo "##### result #####"
ls -l $B/libgcc.a 2>/dev/null | sed 's/^/  /'
if [ -f $B/libgcc.a ]; then
  printf "  members=%s  HA=%s  LO=%s\n" \
    "$(ppc-morphos-ar t $B/libgcc.a | wc -l)" \
    "$(ppc-morphos-readelf -r $B/libgcc.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
    "$(ppc-morphos-readelf -r $B/libgcc.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
fi
echo "  objects built: $(ls $B/*.o 2>/dev/null | wc -l)"
