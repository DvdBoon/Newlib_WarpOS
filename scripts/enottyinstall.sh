#!/bin/sh
# Install the ENOTTY change, with the three checks archive-index-guard asks
# for run BEFORE the copy, and the relink-and-cmp that says whether /gg holds
# exactly the code that reported errno 25 on hardware.
set -u
export PATH=$PATH:/gg/bin
BU=/home/dennis/bu-ppc-install/bin
LD=$BU/ppc-warpos-ld
R=/mnt/d/tmp/Newlib_WarpOS-git
PROVEN=/mnt/d/tmp/enotty-lib/libglosswos.a       # what probe 3 linked
W=/mnt/d/tmp/enotty-build                        # where probe 3 lives
INST=/gg/ppc-warpos/newlib/lib/libglosswos.a

echo "=== 1. the source on disk still matches what probe 3 ran ==="
cd "$R" || exit 1
make -f Makefile.libgloss all 2>&1 | tail -1 | sed 's/^/  /'
P=/mnt/d/tmp/enotty-inst-mem; rm -rf $P; mkdir -p $P
( cd $P && $BU/ppc-warpos-ar x "$PROVEN" )
same=0; diff=0
for o in obj-libgloss/*.o; do
  b=$(basename $o)
  if cmp -s "$o" "$P/$b"; then same=$((same+1)); else diff=$((diff+1)); echo "  DIFFERS $b"; fi
done
printf "  byte-identical %s   differ %s\n" "$same" "$diff"
[ "$diff" = 0 ] || { echo "  STOP: needs a new hardware run"; exit 1; }

echo
echo "=== 2. index checks on what is about to be installed ==="
I=/mnt/d/tmp/enotty-inst-idx; rm -rf $I; mkdir -p $I
( cd $I && $BU/ppc-warpos-ar x "$R/libglosswos.a" )
mem=$($BU/ppc-warpos-ar t "$R/libglosswos.a" | wc -l)
fmt=$(for f in $I/*; do $BU/ppc-warpos-objdump -f "$f" 2>/dev/null; done | grep -c 'file format')
bad=0
for f in $I/*; do
  $BU/ppc-warpos-objdump -f "$f" 2>/dev/null | grep -q elf32-powerpc || {
    bad=$((bad+1)); echo "  NON-ELF $(basename $f)"; }
done
printf "  members %s, objdump read %s, non-ELF %s\n" "$mem" "$fmt" "$bad"
[ "$mem" = "$fmt" ] && [ "$bad" = 0 ] || { echo "  STOP"; exit 1; }
# the symbol is `isatty`, NOT `_isatty` -- an earlier -y check on the wrong
# name printed an empty line and proved nothing
printf "  index has 'T isatty': %s   'T open': %s   'T rename': %s\n" \
  "$($BU/ppc-warpos-nm --defined-only "$R/libglosswos.a" 2>/dev/null | grep -cw 'T isatty')" \
  "$($BU/ppc-warpos-nm --defined-only "$R/libglosswos.a" 2>/dev/null | grep -cw 'T open')" \
  "$($BU/ppc-warpos-nm --defined-only "$R/libglosswos.a" 2>/dev/null | grep -cw 'T rename')"
cp "$R/libglosswos.a" /mnt/d/tmp/enotty-idxtest.a
before=$($BU/ppc-warpos-nm --print-armap /mnt/d/tmp/enotty-idxtest.a 2>/dev/null | grep -c ' in ')
$BU/ppc-warpos-ranlib /mnt/d/tmp/enotty-idxtest.a
after=$($BU/ppc-warpos-nm --print-armap /mnt/d/tmp/enotty-idxtest.a 2>/dev/null | grep -c ' in ')
printf "  armap before %s, after a patched ranlib %s\n" "$before" "$after"
[ "$before" = "$after" ] || { echo "  STOP: index INCOMPLETE"; exit 1; }

echo
echo "=== 3. back up and install ==="
STAMP=$(date +%Y%m%d-%H%M%S)
cp -p "$INST" "$INST.pre-enotty-$STAMP" || exit 1
printf "  backup    %s  %s b\n" "$INST.pre-enotty-$STAMP" "$(stat -c%s $INST.pre-enotty-$STAMP)"
cp "$R/libglosswos.a" "$INST" || exit 1
printf "  installed %s b\n" "$(stat -c%s $INST)"

echo
echo "=== 4. relink probe 3 FROM /gg and cmp against the binary that ran ==="
cd "$W" || exit 1
GGL="-L/gg/ppc-warpos/newlib/lib -L/gg/ppc-warpos/lib"
START="/mnt/d/tmp/wosstart/wosstart68k.o /gg/ppc-warpos/lib/startupwos.o"
TAIL="-lm -lgccwos -lglosswos -lcwos -lglosswos -lgccwos /gg/ppc-warpos/lib/end.o"
$LD -s -o ep3.gg $START ep3.o $GGL $TAIL 2>ep3gg.err || { echo "  LINK FAILED"; head -20 ep3gg.err; exit 1; }
printf "  einvalprobe3: ran %s b, from /gg %s b  %s\n" \
  "$(stat -c%s einvalprobe3.exe)" "$(stat -c%s ep3.gg)" \
  "$(cmp -s einvalprobe3.exe ep3.gg && echo BYTE-IDENTICAL || echo DIFFERS)"
cmp -s einvalprobe3.exe ep3.gg || { echo "  STOP: /gg is not what ran"; exit 1; }
printf "  isatty() now from: "
$LD -y isatty -o /dev/null $START ep3.o $GGL $TAIL 2>&1 \
  | grep -i 'definition of isatty$' | head -1 | sed 's|.*: /|/|'
echo "  -> /gg holds exactly the code that reported errno 25"
