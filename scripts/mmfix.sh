#!/bin/sh
export PATH=/gg/bin:$PATH
BU=/home/dennis/bu-ppc-install/bin
NM=$BU/ppc-amigaos-nm
LD=/home/dennis/bu-ppc-install/bin/ppc-amigaos-ld
G=/gg/ppc-warpos
L=$G/newlib/lib
NEW=/mnt/d/tmp/final/libmikmod.a
REF=/mnt/d/tmp/final/splay_best.exe
W=/mnt/d/tmp/mmfix; rm -rf $W; mkdir -p $W/x; cd $W || exit 1

echo "############ 1. restore the known-good archive first ############"
cp -p $L/libmikmod.a.pre-fix $L/libmikmod.a
printf "  restored: %s b / %s members  HA %s LO %s\n" \
  "$(stat -c%s $L/libmikmod.a)" "$($BU/ppc-amigaos-ar t $L/libmikmod.a | wc -l)" \
  "$($BU/ppc-amigaos-objdump -r $L/libmikmod.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$($BU/ppc-amigaos-objdump -r $L/libmikmod.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"

echo
echo "############ 2. does the unstripped archive even carry debug bytes? ############"
printf "  unstripped %s b   members with .stab/.debug sections: %s\n" \
  "$(stat -c%s $NEW)" "$($BU/ppc-amigaos-objdump -h $NEW 2>/dev/null | grep -cE '\.(stab|debug)')"
printf "  the 68k member's format: %s\n" \
  "$($BU/ppc-amigaos-objdump -f $NEW 2>/dev/null | grep -A1 'drv_ahi_68k' | grep -oE 'file format [a-z0-9-]+' | head -1)"

echo
echo "############ 3. strip ONLY the ELF members, leave the hunk one alone ############"
( cd $W/x && $BU/ppc-amigaos-ar x $NEW )
hunk=0; elf=0; failed=0
for f in $W/x/*.o; do
  if $BU/ppc-amigaos-objdump -f "$f" 2>/dev/null | grep -q 'file format elf32-powerpc'; then
    ppc-morphos-strip --strip-debug "$f" 2>> $W/strip.err || failed=$((failed+1))
    elf=$((elf+1))
  else
    hunk=$((hunk+1))
    printf "  left unstripped (not ELF): %-18s %s\n" "$(basename $f)" \
      "$($BU/ppc-amigaos-objdump -f "$f" 2>/dev/null | grep -oE 'file format [a-z0-9-]+')"
  fi
done
printf "  ELF members stripped %s   non-ELF left alone %s   strip failures %s\n" "$elf" "$hunk" "$failed"
[ -s $W/strip.err ] && head -3 $W/strip.err | sed 's/^/      /'

rm -f $W/fixed.a
( cd $W/x && $BU/ppc-amigaos-ar rc $W/fixed.a *.o )
$BU/ppc-amigaos-ranlib $W/fixed.a
printf "  rebuilt archive %s b / %s members\n" "$(stat -c%s $W/fixed.a)" "$($BU/ppc-amigaos-ar t $W/fixed.a | wc -l)"
printf "  helper symbols in the index: %s\n" \
  "$($NM --defined-only $W/fixed.a 2>/dev/null | awk '$3=="AHI_Submit68k"||$3=="Wait_Fill_Send_68k"' | wc -l)"

echo
echo "############ 4. ASSERT by linking BEFORE installing ############"
cp /mnt/d/tmp/packpragma/config.h .
CC="ppc-morphos-gcc --specs=warpup"
CF="-O2 -mrelocatable -DHAVE_CONFIG_H -I. -I$G/include -I$G/os-includeppc"
$CC $CF -c /mnt/d/tmp/final/amiga.c -o amiga.o 2>/dev/null
$CC $CF -c /mnt/d/tmp/final/splay.c -o splay.o 2>/dev/null
$LD -s -o try.exe /mnt/d/tmp/wosstart/wosstart68k.o $G/lib/startupwos.o \
   splay.o amiga.o $W/fixed.a -L$L -L$G/lib \
   -lgccwos -lm -lglosswos -lcwos -lglosswos -lgccwos $G/lib/end.o 2> try.log
printf "  trial link: %s  undef %s  reloc-err %s\n" \
  "$([ -f try.exe ] && stat -c'%s b' try.exe || echo FAILS)" \
  "$(grep -c 'undefined reference' try.log)" \
  "$(grep -c 'no equivalent for ELF reloc' try.log)"
grep -o "undefined reference to \`[A-Za-z_0-9]*'" try.log | sort -u | sed 's/^/      /'
printf "  vs the binary he confirmed (%s b): %s\n" "$(stat -c%s $REF)" \
  "$(cmp -s try.exe $REF && echo BYTE-IDENTICAL || echo DIFFERS)"
if [ ! -f try.exe ] || [ "$(grep -c 'undefined reference' try.log)" -ne 0 ]; then
  echo "  ASSERT FAILED -- /gg left at the restored 3.3.11 archive, nothing installed."; exit 1; fi
echo "  ASSERT PASSED -- safe to install."
