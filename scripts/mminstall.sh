#!/bin/sh
export PATH=/gg/bin:$PATH
BU=/home/dennis/bu-ppc-install/bin
NM=$BU/ppc-amigaos-nm
LD=/home/dennis/bu-ppc-install/bin/ppc-amigaos-ld
A=/mnt/d/tmp/wos-libs/libmikmod/gz/libmikmod-3.3.17
G=/gg/ppc-warpos
L=$G/newlib/lib
I=$G/include
NEW=/mnt/d/tmp/final/libmikmod.a
REF=/mnt/d/tmp/final/splay_best.exe
W=/mnt/d/tmp/mminstall; rm -rf $W; mkdir -p $W/a_i $W/a_n

echo "############ 1. backups ############"
for f in $L/libmikmod.a $I/mikmod.h; do
  b=$f.pre-fix
  if [ -f "$b" ]; then printf "  %-28s backup exists already\n" "$(basename $f)"
  else cp -p "$f" "$b"; printf "  %-28s -> %s\n" "$(basename $f)" "$(basename $b)"; fi
done

echo
echo "############ 2. strip + install the archive ############"
cp $NEW $W/new.a
ppc-morphos-strip --strip-debug $W/new.a 2> $W/strip.err
ppc-morphos-ranlib $W/new.a
[ -s $W/strip.err ] && sed 's/^/    strip: /' $W/strip.err
cp $W/new.a $L/libmikmod.a
printf "  libmikmod.a %s -> %s b / %s members  HA %s LO %s  debug %s\n" \
  "393814" "$(stat -c%s $L/libmikmod.a)" "$($BU/ppc-amigaos-ar t $L/libmikmod.a | wc -l)" \
  "$($BU/ppc-amigaos-objdump -r $L/libmikmod.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$($BU/ppc-amigaos-objdump -r $L/libmikmod.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)" \
  "$($BU/ppc-amigaos-objdump -h $L/libmikmod.a 2>/dev/null | grep -cE '\.(stab|debug)')"

echo
echo "############ 3. install mikmod.h ############"
cp $A/include/mikmod.h $I/mikmod.h
printf "  mikmod.h %s b   revision: %s\n" "$(stat -c%s $I/mikmod.h)" \
  "$(grep -m1 'LIBMIKMOD_REVISION' $I/mikmod.h | tr -s ' ')"
printf "  identical to the source copy: %s\n" \
  "$(cmp -s $A/include/mikmod.h $I/mikmod.h && echo yes || echo NO)"

echo
echo "############ 4. globals: nothing lost ############"
$NM $L/libmikmod.a.pre-fix 2>/dev/null | awk '$2=="T"||$2=="D"||$2=="B"{print $3}' | sort -u > $W/s_i
$NM $L/libmikmod.a 2>/dev/null | awk '$2=="T"||$2=="D"||$2=="B"{print $3}' | sort -u > $W/s_n
printf "  before %s   after %s\n" "$(wc -l < $W/s_i)" "$(wc -l < $W/s_n)"
printf "  lost : %s\n" "$(comm -23 $W/s_i $W/s_n | tr '\n' ' ')"
printf "  gained (first 12): %s\n" "$(comm -13 $W/s_i $W/s_n | head -12 | tr '\n' ' ')"
printf "  gained total: %s\n" "$(comm -13 $W/s_i $W/s_n | wc -l)"

echo
echo "############ 5. strip proof A: every member, section by section ############"
( cd $W/a_i && $BU/ppc-amigaos-ar x $NEW )
( cd $W/a_n && $BU/ppc-amigaos-ar x $L/libmikmod.a )
d=0; sec=0; miss=0
for f in $W/a_i/*.o; do
  m=$(basename $f)
  [ -f "$W/a_n/$m" ] || { miss=$((miss+1)); echo "    MISSING $m"; continue; }
  for s in .text .data .rodata .rodata.str1.4 .bss .sdata .sbss; do
    ppc-morphos-objcopy -O binary --only-section=$s "$f" $W/i.bin 2>/dev/null
    ppc-morphos-objcopy -O binary --only-section=$s "$W/a_n/$m" $W/n.bin 2>/dev/null
    if [ -s $W/i.bin ] || [ -s $W/n.bin ]; then
      sec=$((sec+1)); cmp -s $W/i.bin $W/n.bin || { d=$((d+1)); echo "    differs: $m $s"; }
    fi
  done
done
printf "  members %s   sections %s   mismatches %s   missing %s\n" \
  "$(ls -1 $W/a_i/*.o | wc -l)" "$sec" "$d" "$miss"

echo
echo "############ 6. strip proof B: rebuild splay_best from /gg alone ############"
CC="ppc-morphos-gcc --specs=warpup"
CF="-O2 -mrelocatable -DHAVE_CONFIG_H -I. -I$G/include -I$G/os-includeppc"
cd $W || exit 1
cp /mnt/d/tmp/packpragma/config.h .
$CC $CF -c /mnt/d/tmp/final/amiga.c -o amiga.o 2> am.log
$CC $CF -c /mnt/d/tmp/final/splay.c -o splay.o 2> sp.log
printf "  compiled with NO -I to the source tree: amiga %s errors / %s warnings, splay %s / %s\n" \
  "$(grep -cE ' error:' am.log)" "$(grep -c 'warning:' am.log)" \
  "$(grep -cE ' error:' sp.log)" "$(grep -c 'warning:' sp.log)"
grep -E ' error:' am.log sp.log | head -5 | sed 's/^/      /'
[ -f amiga.o ] && [ -f splay.o ] || exit 1
$LD -s -o splay_check.exe /mnt/d/tmp/wosstart/wosstart68k.o $G/lib/startupwos.o \
   splay.o amiga.o $L/libmikmod.a -L$L -L$G/lib \
   -lgccwos -lm -lglosswos -lcwos -lglosswos -lgccwos $G/lib/end.o 2> l.log
printf "  relinked from the installed archive+header: %s  undef %s  reloc-err %s\n" \
  "$([ -f splay_check.exe ] && stat -c'%s b' splay_check.exe || echo FAILS)" \
  "$(grep -c 'undefined reference' l.log)" \
  "$(grep -c 'no equivalent for ELF reloc' l.log)"
grep -o "undefined reference to \`[A-Za-z_0-9]*'" l.log | sort -u | head -5 | sed 's/^/      /'
printf "  vs the binary he confirmed works (%s b): %s\n" "$(stat -c%s $REF)" \
  "$(cmp -s splay_check.exe $REF && echo BYTE-IDENTICAL || echo DIFFERS)"
