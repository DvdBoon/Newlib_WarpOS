#!/bin/sh
# Double-check libgloss against the recipe the installed objects were built
# with -- sigmaskbuild.sh:9,18,21 -- not against the 2020 Makefile.
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rl-build
B=/mnt/d/tmp/libgloss-ll-build
R=/mnt/d/tmp/Newlib_WarpOS-git
A=/gg/ppc-warpos/newlib/lib/libglosswos.a
W=/mnt/d/tmp/lgverify; rm -rf $W; mkdir -p $W/obj $W/mem $W/strip
INC="-I. -I$S/libgloss -I$NB/targ-include -I$S/newlib/libc/include"

echo "########## the two recipes, side by side ##########"
echo "  REAL (sigmaskbuild.sh:21):  --specs=warpup -O2 -mrelocatable \$INC   cwd=\$B"
echo "  MINE an hour ago:           --specs=warpup -O2 -g -Wall \$INC        cwd=staging"
echo "  difference: -mrelocatable MISSING from mine, -g and -Wall ADDED, -I. pointed elsewhere"
printf "  B=%s   NB=%s\n" "$B" "$NB"
printf "  config.h in B: %s\n" "$([ -f $B/config.h ] && echo yes || echo NO)"

echo
echo "########## 1. compile all 107 with the REAL recipe ##########"
n=0; err=0; warn=0; ha=0; lo=0
: > $W/fails.txt
for f in $R/libgloss/*.c; do
  b=$(basename $f .c); n=$((n+1))
  ( cd $B && ppc-morphos-gcc --specs=warpup -O2 -mrelocatable $INC -c $f -o $W/obj/$b.o ) > $W/obj/$b.log 2>&1
  rc=$?; e=$(grep -c 'error:' $W/obj/$b.log); w=$(grep -c 'warning:' $W/obj/$b.log)
  [ "$rc" -ne 0 ] || [ "$e" -gt 0 ] && { err=$((err+1)); printf "%s rc=%s e=%s\n" "$b.c" "$rc" "$e" >> $W/fails.txt; }
  warn=$((warn+w))
  if [ -f $W/obj/$b.o ]; then
    ha=$((ha + $(ppc-morphos-readelf -r $W/obj/$b.o 2>/dev/null | grep -c R_PPC_ADDR16_HA)))
    lo=$((lo + $(ppc-morphos-readelf -r $W/obj/$b.o 2>/dev/null | grep -c R_PPC_ADDR16_LO)))
  fi
done
printf "  %s sources: %s failed, %s warning lines\n" "$n" "$err" "$warn"
printf "  RELOCATIONS across all objects: HA=%s LO=%s  (must be 0/0)\n" "$ha" "$lo"
[ -s $W/fails.txt ] && cat $W/fails.txt | sed 's/^/    /'

echo
echo "########## 2. and the check I never did: object vs INSTALLED member ##########"
cd $W/mem && ppc-morphos-ar x $A
printf "  members extracted: %s\n" "$(ls $W/mem | wc -l)"
same=0; diff=0; nomem=0
: > $W/differs.txt
for o in $W/obj/*.o; do
  b=$(basename $o)
  if [ -f "$W/mem/$b" ]; then
    cp $o $W/strip/$b && ppc-morphos-strip --strip-debug $W/strip/$b
    if cmp -s $W/strip/$b $W/mem/$b; then same=$((same+1)); else diff=$((diff+1)); echo "$b" >> $W/differs.txt; fi
  else nomem=$((nomem+1)); echo "NO-MEMBER $b" >> $W/differs.txt; fi
done
printf "  identical to installed: %s   differ: %s   not in archive: %s\n" "$same" "$diff" "$nomem"

echo
echo "########## 3. the ones that differ ##########"
if [ -s $W/differs.txt ]; then
  cat $W/differs.txt | sed 's/^/    /'
  echo "  --- for each, is the CODE different or only metadata? ---"
  grep -v '^NO-MEMBER' $W/differs.txt | while read b; do
    ppc-morphos-objcopy -O binary --only-section=.text $W/strip/$b $W/n.bin 2>/dev/null
    ppc-morphos-objcopy -O binary --only-section=.text $W/mem/$b   $W/m.bin 2>/dev/null
    printf "    %-20s mine %6s b  installed %6s b  .text %s\n" "$b" \
      "$(stat -c%s $W/strip/$b 2>/dev/null)" "$(stat -c%s $W/mem/$b 2>/dev/null)" \
      "$(cmp -s $W/n.bin $W/m.bin && echo IDENTICAL || echo DIFFERS)"
  done
else
  echo "    none"
fi
