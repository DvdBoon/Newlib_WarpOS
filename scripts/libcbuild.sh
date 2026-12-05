#!/bin/sh
# Build libcwos.a with correction 4 (locale.c).  PREDICTION: verify reports
# exactly one differing member, lib_a-locale.o.
set -u
export PATH=$PATH:/gg/bin
R=/mnt/d/tmp/Newlib_WarpOS-git
cd "$R" || exit 1
echo "=== build ==="
make -f Makefile.libc all 2>&1 | tail -8 | sed 's/^/  /'
echo
echo "=== verify (want exactly lib_a-locale.o) ==="
make -f Makefile.libc verify 2>&1 | tail -12 | sed 's/^/  /'
