#!/bin/sh
export PATH=/gg/bin:$PATH
S=/gg/lib/gcc-lib/ppc-morphos/9.2.0/warpup
W=/mnt/d/tmp/specchk2

printf 'int gvar = 42;\nint *gptr = &gvar;\n' > $W/a.c

echo "##### does -mrelocatable reach the assembler through the self_spec? #####"
echo "  --- stock spec, no flag: the as line ---"
ppc-morphos-gcc --specs=$S -O2 -### -c $W/a.c -o $W/a.o 2>&1 \
  | grep -E "/as|as\"" | tail -1 | tr ' ' '\n' | grep -i "reloc" | sed 's/^/      /'
echo "      (nothing above = -mrelocatable not passed to as)"

echo "  --- self_spec copy, no flag: the as line ---"
ppc-morphos-gcc --specs=$W/warpup_self -O2 -### -c $W/a.c -o $W/a.o 2>&1 \
  | grep -E "/as|as\"" | tail -1 | tr ' ' '\n' | grep -i "reloc" | sed 's/^/      /'
echo "      (above = what as receives)"

echo "  --- stock spec WITH the flag, for comparison ---"
ppc-morphos-gcc --specs=$S -O2 -mrelocatable -### -c $W/a.c -o $W/a.o 2>&1 \
  | grep -E "/as|as\"" | tail -1 | tr ' ' '\n' | grep -i "reloc" | sed 's/^/      /'

echo
echo "##### and does it reach cc1 in each case? #####"
for tag in "stock:$S:" "self:$W/warpup_self:" "flag:$S:-mrelocatable"; do
  n=$(echo "$tag" | cut -d: -f1); sp=$(echo "$tag" | cut -d: -f2); fl=$(echo "$tag" | cut -d: -f3)
  r=$(ppc-morphos-gcc --specs=$sp -O2 $fl -### -c $W/a.c -o $W/a.o 2>&1 \
      | grep -E "cc1" | tail -1 | tr ' ' '\n' | grep -ci "mrelocatable")
  printf "  %-6s cc1 gets -mrelocatable: %s\n" "$n" "$r"
done
