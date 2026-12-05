#!/bin/sh
# Comment-only edit to open.c: rebuild and demand that EVERY member still
# matches the installed archive, so /gg and the source stay in step and the
# hardware results keep covering what is on disk.
set -u
export PATH=$PATH:/gg/bin
cd /mnt/d/tmp/Newlib_WarpOS-git || exit 1
make -f Makefile.libgloss all 2>&1 | tail -2 | sed 's/^/  /'
echo
make -f Makefile.libgloss verify 2>&1 | sed 's/^/  /'
