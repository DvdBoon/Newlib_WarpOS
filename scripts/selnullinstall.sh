#!/bin/sh
# Install the select.o that scored 15/15 plus block 5, then PROVE the installed
# archive is what the tested binary contains: relink with no -L override and
# require byte-identity with the delivered probe.
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
NB=/mnt/d/tmp/newlib-rl-build
V=/mnt/d/tmp/wosstart
L=/gg/ppc-warpos/lib
NL=/gg/ppc-warpos/newlib/lib
LD=/home/dennis/bu-ppc-install/bin/ppc-amigaos-ld
K=/mnt/d/tmp/selnullfix
P=$K/patchlib
BK=$NL/libglosswos.a.pre-selnull-20261130

[ -s $P/libglosswos.a ] || { echo "no staged archive"; exit 1; }
[ -s $K/seltest.exe ]   || { echo "no tested probe"; exit 1; }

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

echo
echo "##### the installed archive IS what was tested #####"
$LD -s -o $K/verify.exe $V/wosstart68k.o $L/startupwos.o $K/seltest.o \
   -L$NL -L$L -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
   > /dev/null 2>&1
if cmp -s $K/verify.exe $K/seltest.exe; then
  echo "  BYTE-IDENTICAL to the probe that scored 15/15 with block 5 -- the"
  echo "  installed archive contains exactly the code that was measured."
else
  echo "  *** DIFFERS from the tested probe. Something else changed. ***"
  cmp -l $K/verify.exe $K/seltest.exe 2>/dev/null | wc -l
  exit 1
fi
echo DONE
