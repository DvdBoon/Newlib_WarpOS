#!/bin/sh
export PATH=/gg/bin:$PATH
G9=/mnt/d/tmp/gcc9src/sdk-source/gcc9/gcc-9.2.0
S=/gg/lib/gcc-lib/ppc-morphos/9.2.0/warpup

echo "##### 1. where does 'self_spec' occur in the stock warpup spec? #####"
grep -n "self_spec" $S | sed 's/^/  /'

echo
echo "##### 2. is there already a *self_spec: SECTION (a line starting with it)? #####"
printf "  lines matching ^\\*self_spec:  %s\n" "$(grep -c '^\*self_spec:' $S)"
grep -n "^\*" $S | sed 's/^/    /'

echo
echo "##### 3. where is mrelocatable declared? #####"
grep -rn "^mrelocatable" $G9/gcc/config/rs6000/*.opt 2>/dev/null | sed 's/^/  /'
f=$(grep -rln "^mrelocatable" $G9/gcc/config/rs6000/*.opt 2>/dev/null | head -1)
[ -n "$f" ] && grep -n -A5 "^mrelocatable" "$f" | sed 's/^/  /'

echo
echo "##### 4. does the driver accept -mno-relocatable without complaint? #####"
printf 'int x;\n' > /tmp/o.c
ppc-morphos-gcc --specs=$S -O2 -mno-relocatable -c /tmp/o.c -o /tmp/o.o 2>&1 | head -4 | sed 's/^/  /'
echo "  exit: $?"
echo "  --- and -mrelocatable-lib, which the asm spec also forwards ---"
ppc-morphos-gcc --specs=$S -O2 -mrelocatable-lib -c /tmp/o.c -o /tmp/o2.o 2>&1 | head -3 | sed 's/^/  /'
printf "  HA=%s LO=%s\n" \
  "$(ppc-morphos-readelf -r /tmp/o2.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r /tmp/o2.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
