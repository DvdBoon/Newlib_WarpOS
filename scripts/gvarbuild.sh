#!/bin/sh
# Build gvartest from the INSTALLED archives.  That is deliberate: the question
# is what the installed _unsetenv_r does, so there is no patched -L here and
# therefore no with/without byte-difference check to run.  -y instead has ld
# name which archive supplied the two symbols, so a stale patchlib cannot creep
# in unnoticed.
set -e
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/gcctest
LD=/home/dennis/bu-ppc-install/bin/ppc-warpos-ld
V=/mnt/d/tmp/wosstart
L=/gg/ppc-warpos/lib
NL=/gg/ppc-warpos/newlib/lib

cd $S

echo "=== compile ==="
ppc-morphos-gcc --specs=warpup -O2 -Wall -Wextra -c gvartest.c -o gvartest.o
ls -l gvartest.o

echo
echo "=== hi/lo check: must be 0/0 under -mrelocatable from the spec ==="
ppc-morphos-objdump -r gvartest.o 2>/dev/null \
  | grep -c "ADDR16_HA" | sed 's/^/  HA=/'
ppc-morphos-objdump -r gvartest.o 2>/dev/null \
  | grep -c "ADDR16_LO" | sed 's/^/  LO=/'

echo
echo "=== link with ppc-warpos-ld, straight to hunk ==="
$LD -s -o gvartest.exe $V/wosstart68k.o $L/startupwos.o gvartest.o \
   -L$NL -L$L \
   -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
   -y unsetenv -y _unsetenv_r -y getenv -y _setenv_r 2>&1 \
   | grep -E "definition of|reference to" | sort -u | sed 's/^/  /'

echo
echo "=== what it is ==="
ls -l gvartest.exe
file gvartest.exe

echo
echo "=== the dos.library calls must be present, i.e. not optimised away ==="
ppc-morphos-nm gvartest.o | grep -iE "SetVar|GetVar|DeleteVar|DOSBase" | sed 's/^/  /'

cp gvartest.exe /mnt/d/Downloads/gvartest.exe
echo
echo "delivered: D:\\Downloads\\gvartest.exe"
