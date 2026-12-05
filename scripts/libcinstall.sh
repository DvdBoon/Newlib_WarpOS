#!/bin/sh
# Install libcwos.a with correction 4.  `make install` cannot be used: it
# depends on `verify`, which demands ZERO differing members and so fails by
# design when a correction is the point.  The checks are run explicitly
# instead, in the order archive-index-guard asks for: before the copy.
set -u
export PATH=$PATH:/gg/bin
BU=/home/dennis/bu-ppc-install/bin
LD=$BU/ppc-warpos-ld
R=/mnt/d/tmp/Newlib_WarpOS-git
PROVEN=/mnt/d/tmp/localefix-lib/libcwos.a      # what the probes linked
W=/mnt/d/tmp/localefix-build                   # where those binaries live
B=/mnt/d/tmp/wos-libs/lua/build
INST=/gg/ppc-warpos/newlib/lib/libcwos.a

echo "=== 1. the source on disk still matches what the probes ran ==="
cd "$R" || exit 1
make -f Makefile.libc all 2>&1 | tail -1 | sed 's/^/  /'
P=/mnt/d/tmp/libc-inst-mem; rm -rf $P; mkdir -p $P/new $P/old
( cd $P/new && $BU/ppc-warpos-ar x "$R/libcwos.a" )
( cd $P/old && $BU/ppc-warpos-ar x "$PROVEN" )
same=0; diff=0
for o in $P/new/*.o; do
  b=$(basename $o)
  if cmp -s "$o" "$P/old/$b"; then same=$((same+1)); else diff=$((diff+1)); echo "  DIFFERS $b"; fi
done
printf "  byte-identical %s   differ %s\n" "$same" "$diff"
[ "$diff" = 0 ] || { echo "  STOP: needs a new hardware run"; exit 1; }

echo
echo "=== 2. index checks on what is about to be installed ==="
mem=$($BU/ppc-warpos-ar t "$R/libcwos.a" | wc -l)
fmt=$(for f in $P/new/*.o; do $BU/ppc-warpos-objdump -f "$f" 2>/dev/null; done | grep -c 'file format')
bad=0
for f in $P/new/*.o; do
  $BU/ppc-warpos-objdump -f "$f" 2>/dev/null | grep -q elf32-powerpc || {
    bad=$((bad+1)); echo "  NON-ELF $(basename $f)"; }
done
printf "  members %s, objdump read %s, non-ELF %s\n" "$mem" "$fmt" "$bad"
[ "$mem" = "$fmt" ] && [ "$bad" = 0 ] || { echo "  STOP"; exit 1; }
for s in setlocale __loadlocale localeconv strtod; do
  printf "  index has 'T %-13s': %s\n" "$s" \
    "$($BU/ppc-warpos-nm --defined-only "$R/libcwos.a" 2>/dev/null | grep -cw "T $s")"
done
cp "$R/libcwos.a" /mnt/d/tmp/libc-idxtest.a
before=$($BU/ppc-warpos-nm --print-armap /mnt/d/tmp/libc-idxtest.a 2>/dev/null | grep -c ' in ')
$BU/ppc-warpos-ranlib /mnt/d/tmp/libc-idxtest.a
after=$($BU/ppc-warpos-nm --print-armap /mnt/d/tmp/libc-idxtest.a 2>/dev/null | grep -c ' in ')
printf "  armap before %s, after a patched ranlib %s\n" "$before" "$after"
[ "$before" = "$after" ] || { echo "  STOP: index INCOMPLETE"; exit 1; }

echo
echo "=== 3. back up and install ==="
STAMP=$(date +%Y%m%d-%H%M%S)
cp -p "$INST" "$INST.pre-locale-$STAMP" || exit 1
printf "  backup    %s  %s b\n" "$INST.pre-locale-$STAMP" "$(stat -c%s $INST.pre-locale-$STAMP)"
cp "$R/libcwos.a" "$INST" || exit 1
printf "  installed %s b\n" "$(stat -c%s $INST)"

echo
echo "=== 4. relink FROM /gg and cmp against the binaries that ran ==="
cd "$W" || exit 1
GGL="-L$B -L/gg/ppc-warpos/newlib/lib -L/gg/ppc-warpos/lib"
START="/mnt/d/tmp/wosstart/wosstart68k.o /gg/ppc-warpos/lib/startupwos.o"
TAIL="-lm -lgccwos -lglosswos -lcwos -lglosswos -lgccwos /gg/ppc-warpos/lib/end.o"
rc=0
$LD -s -o lp3.gg $START lp3.o $GGL $TAIL 2>lp3gg.err || { echo "  LINK FAILED lp3"; exit 1; }
if cmp -s localeprobe3.exe lp3.gg; then v=BYTE-IDENTICAL; else v=DIFFERS; rc=1; fi
printf "  localeprobe3: ran %s b, from /gg %s b  %s\n" \
  "$(stat -c%s localeprobe3.exe)" "$(stat -c%s lp3.gg)" "$v"
$LD -s -o lp2.gg $START lp2.o $GGL $TAIL 2>lp2gg.err || { echo "  LINK FAILED lp2"; exit 1; }
if cmp -s localeprobe2.exe lp2.gg; then v=BYTE-IDENTICAL; else v=DIFFERS; rc=1; fi
printf "  localeprobe2: ran %s b, from /gg %s b  %s\n" \
  "$(stat -c%s localeprobe2.exe)" "$(stat -c%s lp2.gg)" "$v"
$LD -s -o lual.gg $START $B/lua_main.o $GGL -llua $TAIL 2>lualgg.err || { echo "  LINK FAILED lua"; exit 1; }
if cmp -s lualoc1.exe lual.gg; then v=BYTE-IDENTICAL; else v=DIFFERS; rc=1; fi
printf "  lualoc1     : ran %s b, from /gg %s b  %s\n" \
  "$(stat -c%s lualoc1.exe)" "$(stat -c%s lual.gg)" "$v"
printf "  setlocale now from: "
$LD -y setlocale -o /dev/null $START lp3.o $GGL $TAIL 2>&1 \
  | grep -i 'definition of setlocale$' | head -1 | sed 's|.*: /|/|'
[ "$rc" = 0 ] && echo "  -> /gg holds exactly the code that refused pt_BR" \
             || { echo "  STOP: /gg is not what ran"; exit 1; }
