#!/bin/sh
export PATH=/gg/bin:$PATH
M=/mnt/d/tmp/minimal

echo "##### 0. SANITY: does nm produce anything at all on these archives? #####"
printf "libgccwos.a total symbols : %s\n" "$(ppc-morphos-nm /gg/ppc-warpos/lib/libgccwos.a 2>/dev/null | wc -l)"
printf "libcwos.a   total symbols : %s\n" "$(ppc-morphos-nm /gg/ppc-warpos/newlib/lib/libcwos.a 2>/dev/null | wc -l)"
printf "startupwos.o symbols      : %s\n" "$(ppc-morphos-nm /gg/ppc-warpos/lib/startupwos.o 2>/dev/null | wc -l)"
echo "--- grep SaveSP across ALL warpos archives, with -A for filenames ---"
ppc-morphos-nm -A /gg/ppc-warpos/lib/*.a /gg/ppc-warpos/newlib/lib/*.a /gg/ppc-warpos/lib/*.o 2>/dev/null | grep -i savesp | head -5
echo "(empty = genuinely absent)"

echo
echo "##### 1. what relocations does -mbaserel32 produce? #####"
ppc-morphos-gcc --specs=warpup -O2 -nostdlib -mbaserel32 -c $M/min.c -o $M/min_b32.o 2>&1
echo "exit: $?"
if [ -f $M/min_b32.o ]; then
  ppc-morphos-readelf -r $M/min_b32.o 2>/dev/null | awk '/^0/{print $3}' | sort | uniq -c | sort -rn
fi

echo
echo "##### 2. -mbaserel32 combined with -mrelocatable? #####"
ppc-morphos-gcc --specs=warpup -O2 -nostdlib -mbaserel32 -mrelocatable -c $M/min.c -o $M/min_b32r.o 2>&1
echo "exit: $?"
if [ -f $M/min_b32r.o ]; then
  ppc-morphos-readelf -r $M/min_b32r.o 2>/dev/null | awk '/^0/{print $3}' | sort | uniq -c | sort -rn
fi

echo
echo "##### 3. for comparison: plain and -mrelocatable again #####"
echo "--- plain ---"
ppc-morphos-readelf -r $M/min_plain.o 2>/dev/null | awk '/^0/{print $3}' | sort | uniq -c | sort -rn
echo "--- -mrelocatable ---"
ppc-morphos-readelf -r $M/min_rel.o 2>/dev/null | awk '/^0/{print $3}' | sort | uniq -c | sort -rn
