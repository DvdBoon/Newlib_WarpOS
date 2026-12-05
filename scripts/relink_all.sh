#!/bin/sh
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rel-build
LB=/mnt/d/tmp/libgloss-rel-build
D=/mnt/d/tmp/diagtest
O=/mnt/d/tmp/hellotest
V=/mnt/d/tmp/wosstart
P=/gg/ppc-warpos/newlib/lib
LD=/home/dennis/bu-ppc-install/bin/ppc-warpos-ld
I=$S/newlib/libc/include

echo "##### rebuild libgloss against the corrected targ-include #####"
cd $LB || exit 1
rm -f $LB/*.o $LB/libglosswos.a
INC="-I. -I$S/libgloss -I$NB/targ-include -I$I"
OK=0; FAIL=0
for o in $(cat $LB/objs2.txt); do
  c=$(echo "$o" | sed 's/\.o$/.c/'); src=$S/libgloss/warpos/$c
  [ -f "$src" ] || continue
  if ppc-morphos-gcc --specs=warpup -O2 -mrelocatable $INC -c "$src" -o "$LB/$o" \
       >/dev/null 2>&1; then OK=$((OK+1)); else FAIL=$((FAIL+1)); echo "  FAILED: $c"; fi
done
ppc-morphos-ar rc $LB/libglosswos.a $LB/*.o 2>/dev/null
ppc-morphos-ranlib $LB/libglosswos.a 2>/dev/null
printf "  compiled=%s failed=%s  members=%s  HA=%s LO=%s\n" "$OK" "$FAIL" \
  "$(ppc-morphos-ar t $LB/libglosswos.a 2>/dev/null | wc -l)" \
  "$(ppc-morphos-readelf -r $LB/libglosswos.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $LB/libglosswos.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"
echo "  --- symbol sets vs the prebuilt libglosswos.a ---"
diff <(ppc-morphos-nm $P/libglosswos.a 2>/dev/null | grep -E " [TDBCRW] " | awk '{print $3}' | sort -u) \
     <(ppc-morphos-nm $LB/libglosswos.a 2>/dev/null | grep -E " [TDBCRW] " | awk '{print $3}' | sort -u) > /tmp/lg.txt
printf "    defined: only-prebuilt=%s  only-mine=%s\n" \
  "$(grep -c '^<' /tmp/lg.txt)" "$(grep -c '^>' /tmp/lg.txt)"
head -8 /tmp/lg.txt | sed 's/^/      /'

echo
echo "##### relink diag4 and hello #####"
for t in "diag4:$D/diag4.o:$D/diag4.exe" "hello:$O/hello.o:$O/hello4.exe"; do
  n=$(echo $t | cut -d: -f1); obj=$(echo $t | cut -d: -f2); out=$(echo $t | cut -d: -f3)
  rm -f $out
  $LD -o $out $V/wosstart68k.o $O/startupwos.o $obj \
     -L$NB -L$LB -L/gg/ppc-warpos/lib \
     -lgccwos -lm -lglosswos -lc -lglosswos -lgccwos \
     /gg/ppc-warpos/lib/end.o > /dev/null 2> $out.trace
  printf "  %-7s ld exit=%s  %s bytes  errors=%s\n" "$n" "$?" \
    "$(stat -c%s $out 2>/dev/null)" \
    "$(grep -cE 'no equivalent|out of range|final link failed' $out.trace)"
done

cp $D/diag4.exe /mnt/d/Downloads/diag4_warpos.exe 2>/dev/null
cp $O/hello4.exe /mnt/d/Downloads/hello_warpos.exe 2>/dev/null
echo "  copied diag4_warpos.exe and hello_warpos.exe to D:\\Downloads"
