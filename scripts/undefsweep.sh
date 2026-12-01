#!/bin/sh
# Undefined-symbol sweep over the INSTALLED WarpOS archives.
#
# Question: does anything shipped under /gg reference a symbol that nothing
# under /gg defines?  That is the one part of the "missing call site" blind
# spot an instrument can see: the dominator pass, pass A and pass B2/B3 all
# walk code that exists, and none of them can notice an absent definition.
#
# Precedent: the campaign note records lstat/utimensat as "declared in newlib
# yet defined in no archive under /gg -- established by link test, not grep".
# This does it by symbol table over every archive at once.
#
# KNOWN ANSWERS ARE WRITTEN FIRST and checked before any finding is reported.
# My errnoaudit.py failed 2 of 6 known answers on its first version; a tool
# that has not reproduced what I already know is not evidence.
export PATH=/gg/bin:$PATH
W=/mnt/d/tmp/undefsweep
rm -rf $W; mkdir -p $W
NM=ppc-morphos-nm

echo "##### 1. the archive set #####"
: > $W/archives.txt
for d in /gg/ppc-warpos/newlib/lib /gg/ppc-warpos/lib /gg/lib /gg/ppc-warpos/libnix/lib; do
  [ -d "$d" ] || continue
  find "$d" -maxdepth 1 -name '*.a' 2>/dev/null >> $W/archives.txt
done
# libdll.a is not his (campaign note, 29 Nov) - excluded, and said so here.
grep -v '/libdll\.a$' $W/archives.txt | sort -u > $W/arch.txt
mv $W/arch.txt $W/archives.txt
printf "  %s archives\n" "$(wc -l < $W/archives.txt)"
sed 's|.*/||' $W/archives.txt | tr '\n' ' ' | fold -w 74 -s | sed 's/^/    /'
: > $W/objects.txt
for o in /gg/ppc-warpos/lib/startupwos.o /gg/ppc-warpos/lib/end.o; do
  [ -f "$o" ] && echo "$o" >> $W/objects.txt
done
printf "  plus %s standalone objects: %s\n" "$(wc -l < $W/objects.txt)" \
  "$(sed 's|.*/||' $W/objects.txt | tr '\n' ' ')"

echo
echo "##### 2. symbol tables #####"
: > $W/raw.txt
while read a; do
  $NM -A "$a" 2>/dev/null | sed "s|^|ARCHIVE |" >> $W/raw.txt
done < $W/archives.txt
while read o; do
  $NM -A "$o" 2>/dev/null | sed "s|^|OBJECT |" >> $W/raw.txt
done < $W/objects.txt
printf "  %s symbol-table lines\n" "$(wc -l < $W/raw.txt)"

# A nm -A line is:  <tag> <path>[:<member>]:<addr> <type> <name>
# Types: U = strong undefined, w/v = WEAK undefined (unresolved is legal),
# everything else = a definition of some kind.
awk '{ t=$(NF-1); n=$NF; if (t=="U") print n }' $W/raw.txt | sort -u > $W/undef.txt
awk '{ t=$(NF-1); n=$NF; if (t=="w"||t=="v") print n }' $W/raw.txt | sort -u > $W/weak.txt
awk '{ t=$(NF-1); n=$NF; if (t!="U"&&t!="w"&&t!="v"&&t!="?") print n }' $W/raw.txt | sort -u > $W/def.txt
printf "  defined %s   strong-undefined %s   weak-undefined %s\n" \
  "$(wc -l < $W/def.txt)" "$(wc -l < $W/undef.txt)" "$(wc -l < $W/weak.txt)"
printf "  a few defined names, to show whether a leading underscore is used:\n"
head -6 $W/def.txt | sed 's/^/      /'

comm -23 $W/undef.txt $W/def.txt > $W/unresolved.txt
comm -23 $W/weak.txt  $W/def.txt > $W/unresolved_weak.txt

echo
echo "##### 3. KNOWN ANSWERS - the tool must reproduce these #####"
bad=0
chk() {   # name  expect(UNRESOLVED|RESOLVED|ABSENT)  why
  n=$1; want=$2; why=$3
  if   grep -qx "$n" $W/def.txt;   then got=RESOLVED
  elif grep -qx "$n" $W/undef.txt || grep -qx "$n" $W/weak.txt; then got=UNRESOLVED
  else got=ABSENT
  fi
  if [ "$got" = "$want" ]; then v="OK  "; else v="WRONG"; bad=1; fi
  printf "  %s %-34s want %-11s got %-11s %s\n" "$v" "$n" "$want" "$got" "$why"
}
chk main       UNRESOLVED "only the user program defines it"
chk __errno    RESOLVED   "libcwos.a, per the stdio pass"
chk __retarget_lock_acquire_recursive RESOLVED "libglosswos.a defines all ten"
chk DOSBase    RESOLVED   "startupwos.o has it in BSS"
chk SetVar     ABSENT     "the PowerUp LP macro emits no call, so no symbol"
chk utimensat  RESOLVED   "FLAC shim supplies it inside libFLAC.a"
if [ $bad = 1 ]; then
  echo
  echo "  A KNOWN ANSWER IS WRONG - the sweep is not trustworthy, stopping."
  echo "  Fix the instrument before reading any finding from it."
  exit 1
fi
echo "  all known answers reproduced"

echo
echo "##### 4. strong undefined symbols that NOTHING under /gg defines #####"
printf "  %s of %s\n" "$(wc -l < $W/unresolved.txt)" "$(wc -l < $W/undef.txt)"
echo "  --- each, with the member that references it ---"
while read s; do
  printf "    %-32s" "$s"
  grep -m3 "[[:space:]]U[[:space:]]$s\$" $W/raw.txt \
    | sed 's|^[A-Z]* /gg/[^ ]*/||; s|:[0-9a-f]* U .*||' | tr '\n' ' '
  c=$(grep -c "[[:space:]]U[[:space:]]$s\$" $W/raw.txt)
  [ "$c" -gt 3 ] && printf "(+%s more)" "$((c-3))"
  echo
done < $W/unresolved.txt

echo
echo "##### 5. weak undefined and unresolved - legal, listed for completeness #####"
printf "  %s\n" "$(wc -l < $W/unresolved_weak.txt)"
head -40 $W/unresolved_weak.txt | sed 's/^/    /'

echo
echo "files: $W/unresolved.txt, $W/raw.txt"
