#!/bin/sh
export PATH=/gg/bin:$PATH
L=/mnt/d/tmp/gcc9src/sdk-source/gcc9/gcc-9.2.0/libgcc
B=/mnt/d/tmp/libgcc-rel-build
ST=$B/gccstub

mkdir -p $ST
cat > $ST/libgcc.mvars <<'EOS'
GCC_CFLAGS =
INHIBIT_LIBC_CFLAGS =
TARGET_SYSTEM_ROOT =
NO_PIE_CFLAGS =
EOS
echo "##### stub libgcc.mvars (the four names gcc/Makefile.in:2034-2042 writes) #####"
cat $ST/libgcc.mvars | sed 's/^/  /'

echo
echo "##### reconfigure with --disable-shared #####"
cd $B || exit 1
$L/configure --host=ppc-morphos --disable-shared \
  CC=ppc-morphos-gcc \
  CFLAGS='--specs=warpup -O2 -mrelocatable' \
  LDFLAGS='--specs=warpup' CPPFLAGS='--specs=warpup' > $B/conf2.log 2>&1
echo "  configure exit: $?"

echo
echo "##### make, with gcc_objdir pointed at the stub #####"
make -k -j"$(nproc)" gcc_objdir=$ST > $B/make2.log 2>&1
echo "  make exit: $?   Error lines: $(grep -c 'Error [0-9]' $B/make2.log)"
grep -E "fatal error|No such file or directory" $B/make2.log | sed 's/^/    /' | sort -u | head -8

echo
echo "##### result #####"
ls -l $B/libgcc.a 2>/dev/null | sed 's/^/  /'
if [ -f $B/libgcc.a ]; then
  printf "  members=%s  HA=%s  LO=%s\n" \
    "$(ppc-morphos-ar t $B/libgcc.a | wc -l)" \
    "$(ppc-morphos-readelf -r $B/libgcc.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
    "$(ppc-morphos-readelf -r $B/libgcc.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
  echo "  prebuilt libgccwos.a for comparison: 152 members, HA=178 LO=264"
fi
printf "  objects built: %s\n" "$(ls $B/*.o 2>/dev/null | wc -l)"
