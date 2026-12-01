#!/bin/sh
# THE TRAP: fdopen.c uses _newlib_flockfile_start/end (fdopen.c:106,144).
# Built in ll-build (_RETARGETABLE_LOCKING undefined) those expand to nothing.
# Built in rl-build they call __retarget_lock_acquire_recursive.
# The installed member has 2 such imports, and MEMORY.md records that my
# fdopen change is committed but NOT in libcwos.a -- so installing it with the
# recipe as it stands would silently remove stdio locking from fdopen.
#
# Measure both, do not argue it.
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
R=/mnt/d/tmp/Newlib_WarpOS-git/newlib
K=/mnt/d/tmp/fdopentest
rm -rf $K; mkdir -p $K

SRC=$R/stdio/fdopen.c
[ -f "$SRC" ] || { echo "no $SRC"; exit 1; }

for tree in ll rl; do
  NB=/mnt/d/tmp/newlib-$tree-build
  ppc-morphos-gcc --specs=warpup -O2 -mrelocatable \
    -I$NB/targ-include -I$S/newlib/libc/include \
    -I$S/newlib/libc/stdio -I$S/newlib/libc/include/sys \
    -DMISSING_SYSCALL_NAMES -c "$SRC" -o $K/fdopen_$tree.o > $K/$tree.log 2>&1
  if [ -f $K/fdopen_$tree.o ]; then
    n=$(ppc-morphos-nm --undefined-only $K/fdopen_$tree.o 2>/dev/null \
        | grep -c "__retarget_lock")
    printf "  %s-build: %s b, retarget-lock imports %s   _RETARGETABLE_LOCKING %s\n" \
      "$tree" "$(stat -c%s $K/fdopen_$tree.o)" "$n" \
      "$(grep -q '#define _RETARGETABLE_LOCKING' $NB/targ-include/newlib.h && echo ON || echo off)"
  else
    printf "  %s-build: DID NOT COMPILE\n" "$tree"
    grep 'error:' $K/$tree.log | head -3 | sed 's/^/      /'
  fi
done

echo
echo "=== the installed member, for comparison ==="
ppc-morphos-ar p /gg/ppc-warpos/newlib/lib/libcwos.a lib_a-fdopen.o > $K/inst.o 2>/dev/null
printf "  installed: %s b, retarget-lock imports %s\n" \
  "$(stat -c%s $K/inst.o 2>/dev/null || echo ABSENT)" \
  "$(ppc-morphos-nm --undefined-only $K/inst.o 2>/dev/null | grep -c '__retarget_lock')"

echo
echo "=== what _newlib_flockfile_start expands to in each tree ==="
for tree in ll rl; do
  NB=/mnt/d/tmp/newlib-$tree-build
  printf '#include <stdio.h>\n#include <sys/lock.h>\nvoid f(FILE*fp){ _newlib_flockfile_start(fp); _newlib_flockfile_end(fp); }\n' > $K/fl.c
  out=$(ppc-morphos-gcc --specs=warpup -I$NB/targ-include \
        -I$S/newlib/libc/include -I$S/newlib/libc/stdio -E $K/fl.c 2>/dev/null \
        | grep -A2 "void f" | tr -d '\n' | sed 's/  */ /g' | cut -c1-150)
  printf "  %s-build: %s\n" "$tree" "$out"
done
