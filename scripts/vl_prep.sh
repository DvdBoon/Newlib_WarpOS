#!/bin/bash
export PATH=/gg/bin:$PATH
T=/mnt/d/tmp/wosstart
rm -rf "$T"; mkdir -p "$T"

# An ELF32 PowerPC relocatable object, exactly as the warpup path produces them.
ppc-morphos-gcc --specs=warpup -O2 -c "$HOME/mos2wos/hello.c" -o "$T/hello.o" || exit 1
echo "=== the object vlink will be given ==="
file -b "$T/hello.o" | sed 's/^/  /'
ppc-morphos-readelf -h "$T/hello.o" | grep -E "Class|Data|Type|Machine" | sed 's/^/  /'

# The WarpOS startup/end objects and libs, copied where a Windows tool can read them.
cp /gg/ppc-warpos/lib/startupwos.o /gg/ppc-warpos/lib/end.o "$T/" 2>/dev/null
cp /gg/ppc-warpos/lib/libgccwos.a "$T/" 2>/dev/null
cp /gg/ppc-warpos/newlib/lib/libcwos.a /gg/ppc-warpos/newlib/lib/libglosswos.a \
   /gg/ppc-warpos/newlib/lib/libm.a "$T/" 2>/dev/null
echo
echo "=== staged in $T ==="
ls -la "$T" | tail -n +2 | awk '{printf "  %10s  %s\n", $5, $NF}'
