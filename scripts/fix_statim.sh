#!/bin/sh
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rel-build
B=/mnt/d/tmp/libgloss-rel-build

echo "##### where is st_atim declared, and what gates it? #####"
grep -rn "st_atim\b" $S/newlib/libc/include/sys/stat.h 2>/dev/null | head -5
echo "--- the surrounding condition ---"
grep -n -B8 "st_atim;" $S/newlib/libc/include/sys/stat.h 2>/dev/null | head -20

echo
echo "##### and in the INSTALLED headers? #####"
grep -n "st_atim\b" /gg/ppc-warpos/newlib/include/sys/stat.h 2>/dev/null | head -3

echo
echo "##### what the installed sys/stat.h uses #####"
grep -n -E "st_atim|st_atime" /gg/ppc-warpos/newlib/include/sys/stat.h 2>/dev/null | head -6

echo
echo "##### does compiling against the INSTALLED headers fix it? #####"
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable \
  -I$B -I$S/libgloss -I/gg/ppc-warpos/newlib/include \
  -c $S/libgloss/warpos/__stdiowin.c -o /tmp/sw_installed.o 2>&1 | head -5
echo "exit with installed headers: $?"

echo
echo "##### or with __POSIX_VISIBLE raised? #####"
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -D_POSIX_C_SOURCE=200809L \
  -I$B -I$S/libgloss -I$NB/targ-include -I$S/newlib/libc/include \
  -c $S/libgloss/warpos/__stdiowin.c -o /tmp/sw_posix.o 2>&1 | head -5
echo "exit with _POSIX_C_SOURCE: $?"
