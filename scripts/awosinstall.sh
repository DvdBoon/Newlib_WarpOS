#!/bin/sh
export PATH=/gg/bin:$PATH
A=/mnt/d/tmp/WarpOS_Ports/libamigawos
G=/mnt/d/tmp/gcctest
V=/mnt/d/tmp/wosstart
L=/gg/ppc-warpos/lib
NL=/gg/ppc-warpos/newlib/lib
LD=/home/dennis/bu-ppc-install/bin/ppc-amigaos-ld

echo "##### 1. where is libamigawos.a already installed? #####"
for d in $L $NL /gg/ppc-warpos/lib /gg/lib /gg/ppc-warpos/newlib/lib; do
  [ -f "$d/libamigawos.a" ] && printf "  %-40s %s bytes\n" "$d/libamigawos.a" "$(stat -c%s $d/libamigawos.a)"
done
printf "  any other copy under /gg: "
find /gg -name 'libamigawos*.a' 2>/dev/null | tr '\n' ' '
echo

echo
echo "##### 2. the shipped archive, for comparison #####"
TGT=$(find /gg -name 'libamigawos.a' 2>/dev/null | head -1)
if [ -z "$TGT" ]; then echo "  not installed anywhere - nothing to replace"; exit 1; fi
printf "  target: %s\n" "$TGT"
ppc-morphos-nm "$TGT" 2>/dev/null | awk '$2=="T"||$2=="D"||$2=="B"||$2=="R"||$2=="A"{print $2" "$3}' | sort -u > /tmp/aw_old.glob
printf "  shipped globals: %s\n" "$(wc -l < /tmp/aw_old.glob)"

echo
echo "##### 3. strip --strip-debug on a copy, check nothing global is lost #####"
cp $A/libamigawos.a /tmp/aw_s.a
ppc-morphos-strip --strip-debug /tmp/aw_s.a 2>/tmp/aw_s.err
ppc-morphos-ranlib /tmp/aw_s.a 2>>/tmp/aw_s.err
ppc-morphos-nm /tmp/aw_s.a 2>/dev/null | awk '$2=="T"||$2=="D"||$2=="B"||$2=="R"||$2=="A"{print $2" "$3}' | sort -u > /tmp/aw_new.glob
printf "  built: %s bytes   stripped: %s bytes\n" "$(stat -c%s $A/libamigawos.a)" "$(stat -c%s /tmp/aw_s.a)"
printf "  globals before strip: %s   after: %s\n" \
  "$(ppc-morphos-nm $A/libamigawos.a 2>/dev/null | awk '$2=="T"||$2=="D"||$2=="B"||$2=="R"||$2=="A"{print $3}' | sort -u | wc -l)" \
  "$(wc -l < /tmp/aw_new.glob)"
[ -s /tmp/aw_s.err ] && sed 's/^/    /' /tmp/aw_s.err | head -3

echo
echo "##### 4. what changes against the shipped archive #####"
echo "  --- gone from the shipped one ---"
comm -23 /tmp/aw_old.glob /tmp/aw_new.glob | sed 's/^/    /'
echo "  --- new or reclassified ---"
comm -13 /tmp/aw_old.glob /tmp/aw_new.glob | sed 's/^/    /'

echo
echo "##### 5. install, with a backup #####"
[ -f "$TGT.pre-fix" ] || cp "$TGT" "$TGT.pre-fix"
cp /tmp/aw_s.a "$TGT"
ls -l "$TGT"* | awk '{printf "    %-52s %s\n", $NF, $5}'
printf "  HA=%s LO=%s\n" \
  "$(ppc-morphos-readelf -r $TGT 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $TGT 2>/dev/null | grep -c R_PPC_ADDR16_LO)"

echo
echo "##### 6. relink the test against the INSTALLED copy via -lamigawos #####"
rm -f /tmp/aw_i.exe
$LD -s -o /tmp/aw_i.exe $V/wosstart68k.o $L/startupwos.o \
   $G/awostest.o $G/absprobe.o \
   -L$(dirname $TGT) -L$NL -L$L -lamigawos \
   -lgccwos -lm -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
   > /tmp/aw_i.out 2> /tmp/aw_i.trace
printf "  ld exit: %s   size: %s   undefined: %s\n" "$?" \
  "$(stat -c%s /tmp/aw_i.exe 2>/dev/null)" \
  "$(grep -c 'undefined reference' /tmp/aw_i.trace)"
grep 'undefined reference' /tmp/aw_i.trace | head -5 | sed 's/^/    /'
if cmp -s /tmp/aw_i.exe /mnt/d/Downloads/awostest_warpos.exe; then
  echo "  byte-identical to the binary that scored 1023"
else
  printf "  differs from the delivered one (%s / %s bytes)\n" \
    "$(stat -c%s /tmp/aw_i.exe 2>/dev/null)" \
    "$(stat -c%s /mnt/d/Downloads/awostest_warpos.exe)"
fi
