#!/bin/sh
# Install bsdsocket.o -- the object behind 63/63 in both modes.
export PATH=/gg/bin:$PATH
V=/mnt/d/tmp/wosstart
L=/gg/ppc-warpos/lib
NL=/gg/ppc-warpos/newlib/lib
LD=/home/dennis/bu-ppc-install/bin/ppc-amigaos-ld
K=/mnt/d/tmp/zerofix
P=$K/patchlib
BK=$NL/libglosswos.a.pre-errnozero-20261201

[ -s $P/libglosswos.a ] || { echo "no staged archive"; exit 1; }
[ -s $K/stacktest.exe ] || { echo "no tested probe"; exit 1; }

echo "##### before #####"
printf "  installed %s b / %s members\n" \
  "$(stat -c%s $NL/libglosswos.a)" "$(ppc-morphos-ar t $NL/libglosswos.a | wc -l)"
cp -p $NL/libglosswos.a $BK || exit 1
printf "  backup -> %s (%s b)\n" "$BK" "$(stat -c%s $BK)"

cp $P/libglosswos.a $NL/libglosswos.a || exit 1
ppc-morphos-ranlib $NL/libglosswos.a

echo "##### after #####"
printf "  installed %s b / %s members   HA=%s LO=%s   debug %s   globals %s\n" \
  "$(stat -c%s $NL/libglosswos.a)" "$(ppc-morphos-ar t $NL/libglosswos.a | wc -l)" \
  "$(ppc-morphos-objdump -r $NL/libglosswos.a 2>/dev/null | grep -c ADDR16_HA)" \
  "$(ppc-morphos-objdump -r $NL/libglosswos.a 2>/dev/null | grep -c ADDR16_LO)" \
  "$(ppc-morphos-objdump -h $NL/libglosswos.a 2>/dev/null | grep -cE '\.debug|\.stab')" \
  "$(ppc-morphos-nm $NL/libglosswos.a 2>/dev/null | awk '$2=="T"||$2=="D"||$2=="B"{print $3}' | sort -u | wc -l)"

echo "  the installed member: one errno store fewer, failure constants intact"
ppc-morphos-ar p $NL/libglosswos.a bsdsocket.o > $K/inst.o 2>/dev/null
printf "    stores via __errno %s   li 115 %s   li 108 %s\n" \
  "$(ppc-morphos-objdump -d $K/inst.o 2>/dev/null | grep -cE '\bstw\s+r[0-9]+,0\(r[0-9]+\)')" \
  "$(ppc-morphos-objdump -d $K/inst.o 2>/dev/null | grep -cE '\bli\s+r[0-9]+,115\b')" \
  "$(ppc-morphos-objdump -d $K/inst.o 2>/dev/null | grep -cE '\bli\s+r[0-9]+,108\b')"
echo "    (5, 2 and 1 are the values measured in the build)"

echo
echo "##### the member matches a --strip-debug copy of its object #####"
cp $K/bsdsocket.o $K/stripped.o
ppc-morphos-strip --strip-debug $K/stripped.o 2>/dev/null
cmp -s $K/stripped.o $K/inst.o \
  && echo "  identical to the stripped object" \
  || echo "  *** DIFFERS even from the stripped object ***"

echo
echo "##### the installed archive IS what he ran, in both modes #####"
$LD -s -o $K/verify.exe $V/wosstart68k.o $L/startupwos.o $K/stacktest.o \
   -L$NL -L$L -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
   > /dev/null 2>&1
if cmp -s $K/verify.exe $K/stacktest.exe; then
  echo "  BYTE-IDENTICAL to the probe that scored 63/63 in both modes."
else
  echo "  *** DIFFERS from the tested probe. ***"
  cmp -l $K/verify.exe $K/stacktest.exe 2>/dev/null | wc -l
  exit 1
fi
echo DONE
