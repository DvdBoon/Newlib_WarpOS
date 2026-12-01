#!/bin/sh
# lockwos.c: the installed member exists (5144 b) but a build with the current
# flags and headers produced no object. Get the WHOLE compile output -- the
# earlier look was cut at six lines of warnings.
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rl-build
B=/mnt/d/tmp/libgloss-ll-build
R=/mnt/d/tmp/Newlib_WarpOS-git/libgloss
K=/mnt/d/tmp/stdiofix
cd $B || exit 1
INC="-I. -I$S/libgloss -I$NB/targ-include -I$S/newlib/libc/include"

echo "=== full compile of lockwos.c, nothing cut ==="
rm -f $K/lockwos.o
ppc-morphos-gcc --specs=warpup -O2 -mrelocatable $INC -c $R/lockwos.c \
  -o $K/lockwos.o > $K/lock.log 2>&1
rc=$?
printf "  exit code %s, object %s\n" "$rc" \
  "$([ -f $K/lockwos.o ] && stat -c'%s b' $K/lockwos.o || echo NOT CREATED)"
printf "  errors %s   warnings %s\n" \
  "$(grep -c 'error:' $K/lock.log)" "$(grep -c 'warning:' $K/lock.log)"
echo "  --- the log in full ---"
cat $K/lock.log | sed 's/^/      /'

echo
echo "=== what _LOCK_T is here, and what lockwos.c assumes ==="
grep -rn "_LOCK_T\|_LOCK_RECURSIVE_T" /gg/ppc-warpos/newlib/include/sys/lock.h \
  2>/dev/null | head -12 | sed 's/^/  /'

echo
echo "=== and what the INSTALLED lockwos.o was built against: its symbols ==="
ppc-morphos-nm --undefined-only $K/inst/lockwos.o 2>/dev/null \
  | awk '{print "      "$NF}' | sort -u
