#!/bin/sh
export PATH=/gg/bin:$PATH
W=/mnt/d/tmp/specchk2
mkdir -p $W

echo "##### 1. before: the section in each spec #####"
for S in /gg/lib/gcc-lib/ppc-morphos/9.2.0/warpup /gg/lib/gcc-lib/ppc-morphos/9.3.0/warpup; do
  [ -f "$S" ] || { printf "  %s: not present\n" "$S"; continue; }
  printf "  --- %s ---\n" "$S"
  grep -n -A2 "^\*self_spec:" "$S" | sed 's/^/    /'
done

echo
echo "##### 2. fill it #####"
python3 -I /mnt/d/tmp/fill_selfspec.py || exit 1

echo
echo "##### 3. after #####"
for S in /gg/lib/gcc-lib/ppc-morphos/9.2.0/warpup /gg/lib/gcc-lib/ppc-morphos/9.3.0/warpup; do
  [ -f "$S" ] || continue
  printf "  --- %s ---\n" "$S"
  grep -n -A2 "^\*self_spec:" "$S" | sed 's/^/    /'
done

echo
echo "##### 4. verify against the INSTALLED spec #####"
printf 'int gvar = 42;\nint *gptr = &gvar;\nextern int other(int);\nint probe(int x){return other(x)+gvar+*gptr;}\n' > $W/v.c
chk () {
  printf "  %-34s HA=%-4s LO=%-4s .got2=%s\n" "$1" \
    "$(ppc-morphos-readelf -r $2 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
    "$(ppc-morphos-readelf -r $2 2>/dev/null | grep -c R_PPC_ADDR16_LO)" \
    "$(ppc-morphos-objdump -h $2 2>/dev/null | grep -c '\.got2')"
}
ppc-morphos-gcc --specs=warpup -O2 -c $W/v.c -o $W/v_plain.o 2>$W/v1.err
echo "  plain --specs=warpup, exit $?"
chk "no flag" $W/v_plain.o
ppc-morphos-gcc --specs=warpup -O2 -mno-relocatable -c $W/v.c -o $W/v_no.o 2>$W/v2.err
echo "  with -mno-relocatable, exit $?"
chk "-mno-relocatable" $W/v_no.o
ppc-morphos-g++ --specs=warpup -O2 -std=gnu++17 -c $W/v.c -o $W/v_cxx.o 2>$W/v3.err
echo "  C++ driver, exit $?"
chk "g++ no flag" $W/v_cxx.o
grep -E "error:|warning:" $W/v1.err $W/v2.err $W/v3.err 2>/dev/null | head -4 | sed 's/^/    /'

echo
echo "##### 5. do the known-good programs still build and link identically? #####"
G=/mnt/d/tmp/gcctest
H=/mnt/d/tmp/hellotest
V=/mnt/d/tmp/wosstart
L=/gg/ppc-warpos/lib
NL=/gg/ppc-warpos/newlib/lib
LD=/home/dennis/bu-ppc-install/bin/ppc-warpos-ld
echo "  --- recompile hello.c with no -mrelocatable on the command line ---"
if [ -f $H/hello.c ]; then
  ppc-morphos-gcc --specs=warpup -O2 -c $H/hello.c -o $W/hello_self.o 2>/dev/null
  chk "hello.o via self_spec" $W/hello_self.o
  if cmp -s $W/hello_self.o $H/hello.o; then echo "    byte-identical to the existing hello.o"
  else echo "    differs from the existing hello.o (which was built with the explicit flag)"; fi
else
  echo "    hello.c not found at $H/hello.c"
fi
