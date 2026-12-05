#!/bin/sh
# Prove devnulltest.c against a real /dev/null before spending an Amiga run.
set -u
T=/mnt/d/tmp/Newlib_WarpOS-git/tests
W=/mnt/d/tmp/devnullhost; rm -rf $W; mkdir -p $W; cd $W || exit 1
echo "=== host compile ==="
if gcc -O2 -Wall -Wextra -DLIBGLOSS_SIZE='"host glibc"' \
     "$T/devnulltest.c" -o devnulltest_host 2>h.err; then
  printf "  built, warnings %s\n" "$(grep -ci warning h.err)"
  grep -i warning h.err | head -10 | sed 's/^/      /'
else
  echo "  COMPILE FAILED:"; head -30 h.err | sed 's/^/      /'; exit 1
fi
echo
echo "=== host run ==="
./devnulltest_host; echo "  exit code $?"
