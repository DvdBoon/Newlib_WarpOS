#!/bin/sh
export PATH=/gg/bin:$PATH
BU=/home/dennis/bu-ppc-install/bin
NM=$BU/ppc-amigaos-nm
LD=/home/dennis/bu-ppc-install/bin/ppc-amigaos-ld
G=/gg/ppc-warpos
L=$G/newlib/lib
NEW=/mnt/d/tmp/final/libmikmod.a
REF=/mnt/d/tmp/final/splay_best.exe
W=/mnt/d/tmp/mmfix; cd $W || exit 1

echo "############ link against the UNSTRIPPED archive ############"
$LD -s -o try2.exe /mnt/d/tmp/wosstart/wosstart68k.o $G/lib/startupwos.o \
   splay.o amiga.o $NEW -L$L -L$G/lib \
   -lgccwos -lm -lglosswos -lcwos -lglosswos -lgccwos $G/lib/end.o 2> try2.log
printf "  unstripped: %s  undef %s  vs verified %s b: %s\n" \
  "$([ -f try2.exe ] && stat -c'%s b' try2.exe || echo FAILS)" \
  "$(grep -c 'undefined reference' try2.log)" "$(stat -c%s $REF)" \
  "$(cmp -s try2.exe $REF && echo BYTE-IDENTICAL || echo DIFFERS)"
printf "  stripped  : %s                vs verified: %s\n" \
  "$(stat -c%s try.exe)" "$(cmp -s try.exe $REF && echo BYTE-IDENTICAL || echo DIFFERS)"

echo
echo "############ so install the UNSTRIPPED one ############"
cp $NEW $L/libmikmod.a
$BU/ppc-amigaos-ranlib $L/libmikmod.a
printf "  installed %s b / %s members  HA %s LO %s  debug-section members %s\n" \
  "$(stat -c%s $L/libmikmod.a)" "$($BU/ppc-amigaos-ar t $L/libmikmod.a | wc -l)" \
  "$($BU/ppc-amigaos-objdump -r $L/libmikmod.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$($BU/ppc-amigaos-objdump -r $L/libmikmod.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)" \
  "$($BU/ppc-amigaos-objdump -h $L/libmikmod.a 2>/dev/null | grep -cE '\.(stab|debug)')"
printf "  helper symbols indexed: %s\n" \
  "$($NM --defined-only $L/libmikmod.a 2>/dev/null | awk '$3=="AHI_Submit68k"||$3=="Wait_Fill_Send_68k"' | wc -l)"

echo
echo "############ final proof: relink from /gg alone ############"
$LD -s -o final.exe /mnt/d/tmp/wosstart/wosstart68k.o $G/lib/startupwos.o \
   splay.o amiga.o $L/libmikmod.a -L$L -L$G/lib \
   -lgccwos -lm -lglosswos -lcwos -lglosswos -lgccwos $G/lib/end.o 2> f.log
printf "  %s  undef %s  reloc-err %s  vs verified: %s\n" \
  "$([ -f final.exe ] && stat -c'%s b' final.exe || echo FAILS)" \
  "$(grep -c 'undefined reference' f.log)" \
  "$(grep -c 'no equivalent for ELF reloc' f.log)" \
  "$(cmp -s final.exe $REF && echo BYTE-IDENTICAL || echo DIFFERS)"

echo
echo "############ the 8 'lost' globals -- what are they really? ############"
for s in activemacro filtermacros filters filtersettings modreader of poslookupcnt remap; do
  printf "  %-16s old: %-28s new: %s\n" "$s" \
    "$($NM $L/libmikmod.a.pre-fix 2>/dev/null | awk -v n=$s '$3==n{printf "%s in %s ", $2, "archive"; exit} END{if(!NR)print "-"}')" \
    "$($NM $L/libmikmod.a 2>/dev/null | awk -v n=$s '$3==n{printf "%s ", $2} $NF==n && $1=="U"{printf "U "}' | head -c40)"
done
printf "  referenced by anything under /gg? "
for s in activemacro filtermacros filters filtersettings modreader of poslookupcnt remap; do
  c=0
  for a in $L/*.a; do
    $NM --undefined-only "$a" 2>/dev/null | awk -v n=$s '$2==n{f=1} END{exit !f}' && c=$((c+1))
  done
  [ "$c" -gt 0 ] && printf "%s(%s) " "$s" "$c"
done
echo
