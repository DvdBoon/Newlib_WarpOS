#!/bin/sh
# Install the rename.c fix into /gg, with the three checks archive-index-guard
# asks for run BEFORE the install, not after:
#   1. list non-ELF members and confirm the expected symbols are in the index
#   2. prove the index is complete -- a PATCHED ranlib on a copy must not add
#      a single symbol (stock ranlib exits 0 and SILENTLY drops entries)
#   3. relink the binaries that passed on hardware FROM THE INSTALLED archive
#      and cmp byte-for-byte against the files he actually ran
# No ranlib runs against /gg: the index travels with the file, and the only
# ranlib here is the patched one, on a throwaway copy.
set -u
export PATH=$PATH:/gg/bin
BU=/home/dennis/bu-ppc-install/bin
LD=$BU/ppc-amigaos-ld
R=/mnt/d/tmp/Newlib_WarpOS-git
STAGE=/mnt/d/tmp/renamefix-lib
W=/mnt/d/tmp/renamefix-build
B=/mnt/d/tmp/wos-libs/lua/build
INST=/gg/ppc-warpos/newlib/lib/libglosswos.a
A=$STAGE/libglosswos.a

echo "=== 1. index check on the archive about to be installed ==="
I=/mnt/d/tmp/renamefix-inst-idx; rm -rf $I; mkdir -p $I
( cd $I && $BU/ppc-amigaos-ar x "$A" )
mem=$($BU/ppc-amigaos-ar t "$A" | wc -l)
fmt=$(for f in $I/*; do $BU/ppc-amigaos-objdump -f "$f" 2>/dev/null; done | grep -c 'file format')
bad=0
for f in $I/*; do
  $BU/ppc-amigaos-objdump -f "$f" 2>/dev/null | grep -q elf32-powerpc || {
    bad=$((bad+1)); echo "  NON-ELF $(basename $f)"; }
done
printf "  members %s, objdump read %s (must be equal), non-ELF %s\n" "$mem" "$fmt" "$bad"
[ "$mem" = "$fmt" ] || { echo "  STOP: objdump could not read every member"; exit 1; }
for s in rename open fstat close fsync isatty; do
  printf "  index has 'T %-7s': %s\n" "$s" \
    "$($BU/ppc-amigaos-nm --defined-only "$A" 2>/dev/null | grep -cw "T $s")"
done

echo
echo "=== 2. is the index COMPLETE?  patched ranlib on a copy must add nothing ==="
cp "$A" /mnt/d/tmp/renamefix-idxtest.a
before=$($BU/ppc-amigaos-nm --print-armap /mnt/d/tmp/renamefix-idxtest.a 2>/dev/null | grep -c ' in ')
$BU/ppc-amigaos-ranlib /mnt/d/tmp/renamefix-idxtest.a
after=$($BU/ppc-amigaos-nm --print-armap /mnt/d/tmp/renamefix-idxtest.a 2>/dev/null | grep -c ' in ')
printf "  armap symbols before %s, after a patched ranlib %s\n" "$before" "$after"
[ "$before" = "$after" ] || { echo "  STOP: the index was INCOMPLETE"; exit 1; }

echo
echo "=== 3. back up and install ==="
STAMP=$(date +%Y%m%d-%H%M%S)
cp -p "$INST" "$INST.pre-renamefix-$STAMP" || exit 1
printf "  backup    %s  %s b\n" "$INST.pre-renamefix-$STAMP" "$(stat -c%s $INST.pre-renamefix-$STAMP)"
cp "$A" "$INST" || exit 1
printf "  installed %s b, identical to the proven archive: %s\n" \
  "$(stat -c%s $INST)" "$(cmp -s "$A" "$INST" && echo YES || echo NO)"
cmp -s "$A" "$INST" || { echo "  STOP"; exit 1; }

echo
echo "=== 4. relink FROM /gg and cmp against what ran on the Amiga ==="
cd "$W" || exit 1
GGL="-L$B -L/gg/ppc-warpos/newlib/lib -L/gg/ppc-warpos/lib"

$LD -s -o renametest1.gg /mnt/d/tmp/wosstart/wosstart68k.o \
   /gg/ppc-warpos/lib/startupwos.o renametest.o \
   $GGL -lm -lgccwos -lglosswos -lcwos -lglosswos -lgccwos \
   /gg/ppc-warpos/lib/end.o 2>rtg.err || { echo "  LINK FAILED"; head -20 rtg.err; exit 1; }
printf "  renametest1: staged %s b, from /gg %s b, byte-identical: %s\n" \
  "$(stat -c%s renametest1.exe)" "$(stat -c%s renametest1.gg)" \
  "$(cmp -s renametest1.exe renametest1.gg && echo YES || echo NO)"

$LD -s -o luaren1.gg /mnt/d/tmp/wosstart/wosstart68k.o \
   /gg/ppc-warpos/lib/startupwos.o $B/lua_main.o \
   $GGL -llua -lm -lgccwos -lglosswos -lcwos -lglosswos -lgccwos \
   /gg/ppc-warpos/lib/end.o 2>lrg.err || { echo "  LINK FAILED"; head -20 lrg.err; exit 1; }
printf "  luaren1    : staged %s b, from /gg %s b, byte-identical: %s\n" \
  "$(stat -c%s luaren1.exe)" "$(stat -c%s luaren1.gg)" \
  "$(cmp -s luaren1.exe luaren1.gg && echo YES || echo NO)"

printf "  rename() now resolves from: "
$LD -y rename -o /dev/null /mnt/d/tmp/wosstart/wosstart68k.o \
   /gg/ppc-warpos/lib/startupwos.o renametest.o \
   $GGL -lm -lgccwos -lglosswos -lcwos -lglosswos -lgccwos \
   /gg/ppc-warpos/lib/end.o 2>&1 | grep -i 'definition of rename$' | head -1

cmp -s renametest1.exe renametest1.gg && cmp -s luaren1.exe luaren1.gg \
  && echo "  BOTH reproduce byte-for-byte from the installed archive" \
  || { echo "  STOP: the relink does not reproduce the hardware-proven binary"; exit 1; }
