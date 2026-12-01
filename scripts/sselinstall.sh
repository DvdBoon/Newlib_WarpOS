#!/bin/sh
# Install the socketselect.o built by sselbuild.sh, with a dated backup.
export PATH=/gg/bin:$PATH
NL=/gg/ppc-warpos/newlib/lib
K=/mnt/d/tmp/sselfix
P=$K/patchlib
BK=$NL/libglosswos.a.pre-ssel-20261130

[ -s $P/libglosswos.a ] || { echo "no staged archive at $P/libglosswos.a -- run sselbuild.sh"; exit 1; }

echo "##### before #####"
printf "  installed %s b / %s members\n" \
  "$(stat -c%s $NL/libglosswos.a)" "$(ppc-morphos-ar t $NL/libglosswos.a | wc -l)"

cp -p $NL/libglosswos.a $BK || exit 1
printf "  backup -> %s (%s b)\n" "$BK" "$(stat -c%s $BK)"

cp $P/libglosswos.a $NL/libglosswos.a || exit 1
ppc-morphos-ranlib $NL/libglosswos.a

echo "##### after #####"
printf "  installed %s b / %s members   HA=%s LO=%s   debug %s\n" \
  "$(stat -c%s $NL/libglosswos.a)" "$(ppc-morphos-ar t $NL/libglosswos.a | wc -l)" \
  "$(ppc-morphos-objdump -r $NL/libglosswos.a 2>/dev/null | grep -c ADDR16_HA)" \
  "$(ppc-morphos-objdump -r $NL/libglosswos.a 2>/dev/null | grep -c ADDR16_LO)" \
  "$(ppc-morphos-objdump -h $NL/libglosswos.a 2>/dev/null | grep -cE '\.debug|\.stab')"

echo "  the installed member now has no li of 5:"
ppc-morphos-ar p $NL/libglosswos.a socketselect.o > $K/inst.o
printf "    li rN,5 = %s    li rN,0 = %s\n" \
  "$(ppc-morphos-objdump -d $K/inst.o 2>/dev/null | grep -cE '\bli\s+r[0-9]+,5\b')" \
  "$(ppc-morphos-objdump -d $K/inst.o 2>/dev/null | grep -cE '\bli\s+r[0-9]+,0\b')"

echo "  globals in the installed archive:"
printf "    %s\n" "$(ppc-morphos-nm $NL/libglosswos.a 2>/dev/null | awk '$2=="T"||$2=="D"||$2=="B"{print $3}' | sort -u | wc -l)"
echo DONE
