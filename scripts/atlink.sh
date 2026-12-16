#!/bin/sh
# Link accesstest the native-hunk way: ppc-amigaos-ld straight to hunk, no elf2exe.
# Recipe copied from assemble.sh:52-54, which is the one that produced the
# hardware-proven envtest.exe.
export PATH=/gg/bin:$PATH
LD=/home/dennis/bu-ppc-install/bin/ppc-amigaos-ld
V=/mnt/d/tmp/wosstart
L=/gg/ppc-warpos/lib
NL=/gg/ppc-warpos/newlib/lib
K=/mnt/d/tmp/glossfix3
P=$K/patchlib
G=/mnt/d/tmp/gcctest
D=/mnt/d/Downloads

echo "##### 0. take the void binary off Downloads #####"
if [ -f $D/accesstest.exe ]; then
  rm -f $D/accesstest.exe
  echo "  removed D:\\Downloads\\accesstest.exe (it was linked via elf2exe3 and"
  echo "  contained the INSTALLED access/rename, not the patched ones)"
else
  echo "  already gone"
fi
[ -x "$LD" ] || { echo "  ppc-amigaos-ld missing at $LD"; exit 1; }

echo
echo "##### 1. compile the probe (-c only; the spec adds -mrelocatable) #####"
ppc-morphos-gcc --specs=warpup -O2 -Wall -c $G/accesstest.c -o $K/accesstest.o \
  > $K/at_c.log 2>&1
printf "  exit %s  %s b  errors %s  warnings %s  HA=%s LO=%s\n" "$?" \
  "$([ -f $K/accesstest.o ] && stat -c%s $K/accesstest.o || echo NONE)" \
  "$(grep -c 'error:' $K/at_c.log)" "$(grep -c 'warning:' $K/at_c.log)" \
  "$(ppc-morphos-readelf -r $K/accesstest.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $K/accesstest.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
grep -E 'error:|warning:' $K/at_c.log | head -5 | sed 's/^/      /'
[ -f $K/accesstest.o ] || exit 1

link() {   # $1 = output, $2.. = extra -L ahead of the installed ones
  out=$1; shift
  $LD -s -o "$out" $V/wosstart68k.o $L/startupwos.o $K/accesstest.o \
     "$@" -L$NL -L$L -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
     -y access -y rename > "$out.out" 2> "$out.err"
  printf "  %-26s ld exit %s  %7s b  undefined %s  elf2exe mentions %s\n" \
    "$(basename $out)" "$?" "$(stat -c%s "$out" 2>/dev/null || echo NONE)" \
    "$(grep -c 'undefined reference' "$out.err")" \
    "$(cat "$out.out" "$out.err" | grep -ci 'elf2exe')"
  grep -m5 'undefined reference' "$out.err" | sed 's/^/      /'
  # ld -y says which archive actually supplied each symbol
  cat "$out.out" "$out.err" 2>/dev/null \
    | grep -E "definition of _?(access|rename)$" \
    | sed "s#$LD: ##" | sed 's/^/        /'
}

echo
echo "##### 2. link twice: patched archive first, then installed only #####"
link $K/at_patched.exe   -L$P
link $K/at_installed.exe

echo
echo "##### 3. the check that failed last time: they MUST differ #####"
if [ ! -s $K/at_patched.exe ] || [ ! -s $K/at_installed.exe ]; then
  echo "  a link produced nothing - stopping"; exit 1
fi
if cmp -s $K/at_patched.exe $K/at_installed.exe; then
  echo "  IDENTICAL -- the patched archive was NOT used. Do not deliver this."
  exit 1
else
  echo "  DIFFER -- the patched access.o/rename.o are in at_patched.exe"
  cmp -l $K/at_patched.exe $K/at_installed.exe 2>/dev/null | wc -l \
    | sed 's/^/      differing bytes: /'
fi

echo
echo "##### 4. is it really a hunk executable, with no elf2exe anywhere? #####"
file $K/at_patched.exe | sed 's/^/  /'
printf "  elf2exe in either link log: %s\n" \
  "$(cat $K/at_patched.exe.out $K/at_patched.exe.err $K/at_installed.exe.out \
      $K/at_installed.exe.err 2>/dev/null | grep -ci elf2exe)"

echo
echo "##### 5. deliver the patched one #####"
cp $K/at_patched.exe $D/accesstest.exe
printf "  delivered: %s b   identical to the link output: %s\n" \
  "$(stat -c%s $D/accesstest.exe)" \
  "$(cmp -s $D/accesstest.exe $K/at_patched.exe && echo yes || echo NO)"
printf "  /gg untouched: libglosswos.a %s b (patched, not installed: %s b)\n" \
  "$(stat -c%s $NL/libglosswos.a)" "$(stat -c%s $P/libglosswos.a)"
echo DONE
