#!/bin/sh
# Build einvalprobe2.exe against the INSTALLED archive (ae6bc62 is already in
# /gg), so no staging is needed.  Raw DOS calls only; nothing in libgloss
# sits between the probe and the numbers it reports.
set -u
export PATH=$PATH:/gg/bin
BU=/home/dennis/bu-ppc-install/bin
LD=$BU/ppc-warpos-ld
T=/mnt/d/tmp/Newlib_WarpOS-git/tests
W=/mnt/d/tmp/einvalprobe-build
DL=/mnt/d/Downloads/lua-5.5.1-tests
A=/gg/ppc-warpos/newlib/lib/libglosswos.a
SZ=$(stat -c%s $A)
mkdir -p "$W"; cd "$W" || exit 1

echo "=== compile (archive stamp $SZ b) ==="
if ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -Wall -Wextra \
     -DLIBGLOSS_SIZE="\"$SZ bytes\"" -c "$T/einvalprobe2.c" -o einvalprobe2.o 2>np.err; then
  printf "  einvalprobe2.o %s b, warnings %s\n" "$(stat -c%s einvalprobe2.o)" "$(grep -ci warning np.err)"
  grep -i warning np.err | head -12 | sed 's/^/      /'
else
  echo "  COMPILE FAILED:"; head -30 np.err | sed 's/^/      /'; exit 1
fi

echo
echo "=== link ==="
if $LD -s -o einvalprobe2.exe /mnt/d/tmp/wosstart/wosstart68k.o \
     /gg/ppc-warpos/lib/startupwos.o einvalprobe2.o \
     -L/gg/ppc-warpos/newlib/lib -L/gg/ppc-warpos/lib \
     -lm -lgccwos -lglosswos -lcwos -lglosswos -lgccwos \
     /gg/ppc-warpos/lib/end.o 2>npl.err; then
  printf "  einvalprobe2.exe %s b, undefined %s, reloc errors %s\n" \
    "$(stat -c%s einvalprobe2.exe)" "$(grep -ci undefined npl.err)" \
    "$(grep -ci 'not supported\|out of range' npl.err)"
else
  echo "  LINK FAILED:"; head -30 npl.err | sed 's/^/      /'; exit 1
fi

cp einvalprobe2.exe "$DL/einvalprobe2.exe" || exit 1
printf "  delivered %s  %s b\n" "$DL/einvalprobe2.exe" "$(stat -c%s $DL/einvalprobe2.exe)"
