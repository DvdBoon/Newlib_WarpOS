#!/bin/sh
# Install the three objects that scored 31/31, then PROVE the installed archive
# is what the tested binary contains: relink with no -L override and require
# byte-identity with the probe he ran.
export PATH=/gg/bin:$PATH
V=/mnt/d/tmp/wosstart
L=/gg/ppc-warpos/lib
NL=/gg/ppc-warpos/newlib/lib
LD=/home/dennis/bu-ppc-install/bin/ppc-amigaos-ld
K=/mnt/d/tmp/threefix
P=$K/patchlib
BK=$NL/libglosswos.a.pre-allocerrno-20261201

[ -s $P/libglosswos.a ] || { echo "no staged archive"; exit 1; }
[ -s $K/alloctest.exe ] || { echo "no tested probe"; exit 1; }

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
printf "  __memamiga_avail now defined in the installed archive: %s\n" \
  "$(ppc-morphos-nm --defined-only $NL/libglosswos.a 2>/dev/null | grep -c ' T _*__memamiga_avail$')"

echo
echo "##### each member matches a --strip-debug copy of its object #####"
# Comparing a member against the RAW object says DIFFERS: staging strips the
# archive (threebuild.sh), so the member is the stripped form. That caught me
# out on 1 Dec; compare against a stripped copy.
for b in malloc realloc getpass; do
  ppc-morphos-ar p $NL/libglosswos.a $b.o > $K/$b.inst.o 2>/dev/null
  cp $K/$b.o $K/$b.stripped.o
  ppc-morphos-strip --strip-debug $K/$b.stripped.o 2>/dev/null
  cmp -s $K/$b.stripped.o $K/$b.inst.o \
    && printf "  %-9s identical to the stripped object\n" "$b.o" \
    || printf "  %-9s *** DIFFERS even from the stripped object ***\n" "$b.o"
done

echo
echo "##### the installed archive IS what he ran #####"
$LD -s -o $K/verify.exe $V/wosstart68k.o $L/startupwos.o $K/alloctest.o \
   -L$NL -L$L -lgccwos -lglosswos -lcwos -lglosswos -lgccwos $L/end.o \
   > /dev/null 2>&1
if cmp -s $K/verify.exe $K/alloctest.exe; then
  echo "  BYTE-IDENTICAL to the probe that scored 31/31 -- the installed"
  echo "  archive contains exactly the code that was measured."
else
  echo "  *** DIFFERS from the tested probe. Something else changed. ***"
  cmp -l $K/verify.exe $K/alloctest.exe 2>/dev/null | wc -l
  exit 1
fi
echo DONE
