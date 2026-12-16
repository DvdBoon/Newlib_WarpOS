#!/bin/sh
# Install the access.c/rename.c fixes after the 511/511 hardware pass.
# Modelled on glossinstall2.sh, with its step 2 replaced: that step linked with
# ppc-morphos-gcc, which goes through elf2exe3 and ignores -L. Here the sanity
# link is ppc-amigaos-ld against the INSTALLED archive only.
export PATH=/gg/bin:$PATH
NL=/gg/ppc-warpos/newlib/lib
L=/gg/ppc-warpos/lib
V=/mnt/d/tmp/wosstart
K=/mnt/d/tmp/glossfix3
P=$K/patchlib
LD=/home/dennis/bu-ppc-install/bin/ppc-amigaos-ld
STAMP=$(date +%Y%m%d)
BAK=$NL/libglosswos.a.pre-accessrename-$STAMP

[ -f $P/libglosswos.a ] || { echo "no patched archive at $P"; exit 1; }
[ -f /mnt/d/Downloads/accesstest.exe ] || { echo "no tested binary to compare against"; exit 1; }

echo "##### 1. install, keeping a dated backup #####"
printf "  before: %s b  %s members\n" \
  "$(stat -c%s $NL/libglosswos.a)" "$(ppc-morphos-ar t $NL/libglosswos.a | wc -l)"
[ -f "$BAK" ] || cp $NL/libglosswos.a "$BAK"
cp $P/libglosswos.a $NL/libglosswos.a
printf "  after : %s b  %s members\n" \
  "$(stat -c%s $NL/libglosswos.a)" "$(ppc-morphos-ar t $NL/libglosswos.a | wc -l)"
printf "  installed copy identical to the tested one: %s\n" \
  "$(cmp -s $P/libglosswos.a $NL/libglosswos.a && echo yes || echo NO)"
printf "  HA=%s LO=%s  debug bytes=%s\n" \
  "$(ppc-morphos-readelf -r $NL/libglosswos.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $NL/libglosswos.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)" \
  "$(ppc-morphos-objdump -h $NL/libglosswos.a 2>/dev/null | awk '$2 ~ /^\.(stab|stabstr|debug)/ { s += strtonum("0x" $3) } END { print s+0 }')"
echo "  --- every backup beside it ---"
ls -l $NL/libglosswos.a* | awk '{printf "    %-66s %s\n", $NF, $5}'

echo
echo "##### 2. relink the probe from the INSTALLED archive, no -L override #####"
rm -f $K/at_inst.exe
$LD -s -o $K/at_inst.exe $V/wosstart68k.o $L/startupwos.o $K/accesstest.o \
   -L$NL -L$L -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
   -y access -y rename > $K/ai.out 2> $K/ai.err
printf "  ld exit %s  size %s  undefined %s\n" "$?" \
  "$(stat -c%s $K/at_inst.exe 2>/dev/null)" "$(grep -c 'undefined reference' $K/ai.err)"
cat $K/ai.out $K/ai.err 2>/dev/null | grep -E "definition of _?(access|rename)$" \
  | sed "s#$LD: ##" | sed 's/^/      /'
printf "  BYTE-IDENTICAL to the binary that passed 511/511: %s\n" \
  "$(cmp -s $K/at_inst.exe /mnt/d/Downloads/accesstest.exe && echo YES || echo no)"

echo
echo "##### 3. the two members, as installed vs as built #####"
for m in access.o rename.o; do
  T=$(mktemp -d); ( cd $T && ppc-morphos-ar x $NL/libglosswos.a $m 2>/dev/null )
  printf "  %-10s %6s b installed, identical to the object built: %s\n" "$m" \
    "$(stat -c%s $T/$m 2>/dev/null)" \
    "$(cmp -s $T/$m $K/$m && echo yes || echo NO)"
  rm -rf $T
done

echo
echo "##### 4. nothing else in the archive moved #####"
rm -rf $K/i_now; mkdir -p $K/i_now
( cd $K/i_now && ppc-morphos-ar x "$BAK" )
diffn=0
for f in $K/i_now/*.o; do
  m=$(basename $f); T=$(mktemp -d)
  ( cd $T && ppc-morphos-ar x $NL/libglosswos.a $m 2>/dev/null )
  cmp -s "$f" "$T/$m" || { diffn=$((diffn+1)); echo "    differs: $m"; }
  rm -rf $T
done
printf "  members differing from the pre-install backup: %s of %s\n" \
  "$diffn" "$(ls -1 $K/i_now/*.o | wc -l)"
echo DONE
