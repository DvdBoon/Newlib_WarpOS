#!/bin/sh
# Three comment-only edits landed AFTER einvalprobe3.exe ran (the isatty.c
# chain writeup, and the two citations it invalidated).  Prove they changed no
# object: every member must match the STAGED archive that probe 3 linked, or
# the hardware result does not cover what is on disk.
set -u
export PATH=$PATH:/gg/bin
BU=/home/dennis/bu-ppc-install/bin
R=/mnt/d/tmp/Newlib_WarpOS-git
PROVEN=/mnt/d/tmp/enotty-lib/libglosswos.a
cd "$R" || exit 1

echo "=== rebuild ==="
make -f Makefile.libgloss all 2>&1 | tail -2 | sed 's/^/  /'

echo
echo "=== every member vs the archive probe 3 actually ran ==="
P=/mnt/d/tmp/enotty-proven-mem; rm -rf $P; mkdir -p $P
( cd $P && $BU/ppc-amigaos-ar x "$PROVEN" )
same=0; diff=0
for o in obj-libgloss/*.o; do
  b=$(basename $o)
  if cmp -s "$o" "$P/$b"; then same=$((same+1)); else diff=$((diff+1)); echo "  DIFFERS $b"; fi
done
printf "  byte-identical %s   differ %s\n" "$same" "$diff"
[ "$diff" = 0 ] && echo "  -> the comment edits changed no object; probe 3's result stands" \
               || { echo "  STOP: needs a new hardware run"; exit 1; }

echo
echo "=== and vs what is INSTALLED (want exactly isatty.o) ==="
make -f Makefile.libgloss verify 2>&1 | tail -3 | sed 's/^/  /'
