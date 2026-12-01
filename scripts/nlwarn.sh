#!/bin/sh
export PATH=/gg/bin:$PATH
R=/mnt/d/tmp/Newlib_WarpOS-git/newlib
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0/newlib/libc
B=/mnt/d/tmp/newlib-rl-build/libc
O=/tmp/nlwarn; rm -rf $O; mkdir -p $O

DEFS='-DPACKAGE_NAME="newlib" -DPACKAGE_TARNAME="newlib" -DPACKAGE_VERSION="3.2.0" -DPACKAGE_BUGREPORT="" -DPACKAGE_URL=""'
BASE='-fno-builtin -DMISSING_SYSCALL_NAMES -DHAVE_INIT_FINI --specs=warpup -O2 -mrelocatable -DMALLOC_PROVIDED'
WARN='-Wall -Wextra'

for spec in reent/openr.c reent/renamer.c \
            stdio/fdopen.c stdio/findfp.c stdio/fopen.c stdio/freopen.c \
            stdio/mktemp.c stdio/printf.c stdio/tmpfile.c \
            stdlib/exit.c stdlib/getenv_r.c; do
  d=${spec%%/*}; f=${spec##*/}
  echo "######## $spec ########"
  ( cd $B/$d && ppc-morphos-gcc $DEFS -I$R/$d -I. -I$S/$d $BASE $WARN \
      -c $R/$spec -o $O/$d-$f.o 2>&1 | sed "s#$R/##; s#$S/##; s/^/  /" )
done
echo
echo "######## objects produced ########"
ls -l $O | sed 's/^/  /'
