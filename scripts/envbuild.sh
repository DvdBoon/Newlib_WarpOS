#!/bin/sh
export PATH=/gg/bin:$PATH
R=/mnt/d/tmp/Newlib_WarpOS-git/newlib
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0/newlib/libc
B=/mnt/d/tmp/newlib-rl-build/libc
O=/tmp/envobj; rm -rf $O; mkdir -p $O

DEFS='-DPACKAGE_NAME="newlib" -DPACKAGE_TARNAME="newlib" -DPACKAGE_VERSION="3.2.0" -DPACKAGE_BUGREPORT="" -DPACKAGE_URL=""'
BASE='-fno-builtin -DMISSING_SYSCALL_NAMES -DHAVE_INIT_FINI --specs=warpup -O2 -mrelocatable -DMALLOC_PROVIDED'

for f in getenv_r.c setenv_r.c; do
  echo "######## $f ########"
  ( cd $B/stdlib && ppc-morphos-gcc $DEFS -I$R/stdlib -I. -I$S/stdlib $BASE -Wall -Wextra \
      -c $R/stdlib/$f -o $O/${f%.c}.o 2>&1 | sed "s#$R/##; s#$S/##; s/^/  /" )
  if [ -f "$O/${f%.c}.o" ]; then echo "  -> built $(stat -c%s $O/${f%.c}.o) bytes"; else echo "  -> FAILED"; fi
done

echo
echo "######## relocation check: HA / LO must be 0 ########"
for o in $O/*.o; do
  ha=$(ppc-morphos-objdump -r "$o" 2>/dev/null | grep -c "R_PPC_ADDR16_HA")
  lo=$(ppc-morphos-objdump -r "$o" 2>/dev/null | grep -c "R_PPC_ADDR16_LO")
  printf "  %-14s HA=%s LO=%s\n" "$(basename $o)" "$ha" "$lo"
done

echo
echo "######## symbols: the new init/exit hooks and what they import ########"
ppc-morphos-nm $O/getenv_r.o | sed 's/^/  /'
echo "  --- setenv_r.o ---"
ppc-morphos-nm $O/setenv_r.o | sed 's/^/  /'
