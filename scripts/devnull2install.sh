#!/bin/sh
# 1. Prove the open.c COMMENT edit is inert: rebuild and compare every object
#    against the members of the archive that actually ran on the Amiga.
#    If open.o differs, the hardware result does not cover what is on disk and
#    the install must stop for a fresh hardware run.
# 2. Then the same checks as the rename install: index, armap differential,
#    backup, install, and relink-and-cmp against the three tested binaries.
set -u
export PATH=$PATH:/gg/bin
BU=/home/dennis/bu-ppc-install/bin
LD=$BU/ppc-warpos-ld
R=/mnt/d/tmp/Newlib_WarpOS-git
PROVEN=/mnt/d/tmp/devnull2-lib/libglosswos.a      # the archive the Amiga ran
W=/mnt/d/tmp/devnull2-build                       # the binaries it ran
B=/mnt/d/tmp/wos-libs/lua/build
INST=/gg/ppc-warpos/newlib/lib/libglosswos.a

echo "=== 1. rebuild after the comment edit ==="
cd "$R" || exit 1
make -f Makefile.libgloss all 2>&1 | tail -2 | sed 's/^/  /'
printf "  proven archive %s b, rebuilt %s b\n" "$(stat -c%s $PROVEN)" "$(stat -c%s $R/libglosswos.a)"

echo
echo "=== 2. is the comment edit inert?  every member vs the proven archive ==="
P=/mnt/d/tmp/devnull2-proven-mem; rm -rf $P; mkdir -p $P
( cd $P && $BU/ppc-warpos-ar x "$PROVEN" )
same=0; diff=0
for o in obj-libgloss/*.o; do
  b=$(basename $o)
  if cmp -s "$o" "$P/$b"; then same=$((same+1)); else diff=$((diff+1)); echo "  DIFFERS $b"; fi
done
printf "  byte-identical %s   differ %s\n" "$same" "$diff"
if [ "$diff" != 0 ]; then
  echo "  STOP: the source on disk is NOT what the Amiga ran.  Needs a new"
  echo "        hardware run before any install."
  exit 1
fi
echo "  -> the comment edit changed no object; the hardware result stands"

echo
echo "=== 3. index checks on what is about to be installed ==="
I=/mnt/d/tmp/devnull2-inst-idx; rm -rf $I; mkdir -p $I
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
for s in __amigapath open rename; do
  printf "  index has 'T %-11s': %s\n" "$s" \
    "$($BU/ppc-warpos-nm --defined-only "$R/libglosswos.a" 2>/dev/null | grep -cw "T $s")"
done
cp "$R/libglosswos.a" /mnt/d/tmp/devnull2-idxtest.a
before=$($BU/ppc-warpos-nm --print-armap /mnt/d/tmp/devnull2-idxtest.a 2>/dev/null | grep -c ' in ')
$BU/ppc-warpos-ranlib /mnt/d/tmp/devnull2-idxtest.a
after=$($BU/ppc-warpos-nm --print-armap /mnt/d/tmp/devnull2-idxtest.a 2>/dev/null | grep -c ' in ')
printf "  armap before %s, after a patched ranlib %s (must be equal)\n" "$before" "$after"
[ "$before" = "$after" ] || { echo "  STOP: index INCOMPLETE"; exit 1; }

echo
echo "=== 4. back up and install ==="
STAMP=$(date +%Y%m%d-%H%M%S)
cp -p "$INST" "$INST.pre-devnull-$STAMP" || exit 1
printf "  backup    %s  %s b\n" "$INST.pre-devnull-$STAMP" "$(stat -c%s $INST.pre-devnull-$STAMP)"
cp "$R/libglosswos.a" "$INST" || exit 1
printf "  installed %s b, cmp vs the proven archive: %s\n" "$(stat -c%s $INST)" \
  "$(cmp -s "$PROVEN" "$INST" && echo IDENTICAL || echo DIFFERS)"

echo
echo "=== 5. relink all three FROM /gg and cmp against what the Amiga ran ==="
cd "$W" || exit 1
GGL="-L$B -L/gg/ppc-warpos/newlib/lib -L/gg/ppc-warpos/lib"
START="/mnt/d/tmp/wosstart/wosstart68k.o /gg/ppc-warpos/lib/startupwos.o"
TAIL="-lm -lgccwos -lglosswos -lcwos -lglosswos -lgccwos /gg/ppc-warpos/lib/end.o"
rc=0
for n in devnulltest renametest; do
  $LD -s -o $n.gg $START $n.o $GGL $TAIL 2>$n.gg.err || { echo "  LINK FAILED $n"; exit 1; }
  if cmp -s ${n}2.exe $n.gg; then v=IDENTICAL; else v=DIFFERS; rc=1; fi
  printf "  %-16s ran %s b, from /gg %s b  %s\n" "${n}2.exe" \
    "$(stat -c%s ${n}2.exe)" "$(stat -c%s $n.gg)" "$v"
done
$LD -s -o luadev.gg $START $B/lua_main.o $GGL -llua $TAIL 2>lua.gg.err || { echo "  LINK FAILED lua"; exit 1; }
if cmp -s luadev2.exe luadev.gg; then v=IDENTICAL; else v=DIFFERS; rc=1; fi
printf "  %-16s ran %s b, from /gg %s b  %s\n" "luadev2.exe" \
  "$(stat -c%s luadev2.exe)" "$(stat -c%s luadev.gg)" "$v"
for sym in __amigapath open; do
  printf "  %-12s now from: " "$sym"
  $LD -y $sym -o /dev/null $START devnulltest.o $GGL $TAIL 2>&1 \
    | grep -i "definition of $sym\$" | head -1 | sed 's|.*: /|/|'
done
[ "$rc" = 0 ] && echo "  ALL THREE reproduce byte-for-byte from the installed archive" \
             || { echo "  STOP: a relink does not reproduce the tested binary"; exit 1; }
