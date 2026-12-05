#!/bin/sh
# Validate renametest.c against a KNOWN-CORRECT rename() before trusting it
# to judge the Amiga's.  If a POSIX-conforming rename does not pass every
# check, the test is wrong, not the library.
set -u
T=/mnt/d/tmp/Newlib_WarpOS-git/tests
W=/mnt/d/tmp/renamehost; rm -rf $W; mkdir -p $W; cd $W || exit 1

echo "=== host compile ==="
if gcc -O2 -Wall -Wextra -DPFX='"./"' -DLIBGLOSS_SIZE='"host glibc"' \
     "$T/renametest.c" -o renametest_host 2>h.err; then
  printf "  built, warnings %s\n" "$(grep -ci warning h.err)"
  grep -i warning h.err | head -10 | sed 's/^/      /'
else
  echo "  COMPILE FAILED:"; head -30 h.err | sed 's/^/      /'; exit 1
fi

echo
echo "=== host run (glibc rename, which is POSIX-correct) ==="
./renametest_host; rc=$?
echo "  exit code $rc"
