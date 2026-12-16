#!/bin/sh
# isatty.c: three EINVAL -> ENOTTY.  Five other files changed only a stale
# line citation, so the PREDICTION is: exactly one differing member,
# isatty.o.  If close.o/fcntl.o/fstat.o/fsync.o/socketselect.o differ too,
# something other than a comment changed in them and the build stops.
set -u
export PATH=$PATH:/gg/bin
BU=/home/dennis/bu-ppc-install/bin
LD=$BU/ppc-amigaos-ld
R=/mnt/d/tmp/Newlib_WarpOS-git
T=$R/tests
STAGE=/mnt/d/tmp/enotty-lib
W=/mnt/d/tmp/enotty-build
DL=/mnt/d/Downloads/lua-5.5.1-tests
INST=/gg/ppc-warpos/newlib/lib/libglosswos.a

echo "=== 1. build ==="
cd "$R" || exit 1
make -f Makefile.libgloss all 2>&1 | tail -2 | sed 's/^/  /'

echo
echo "=== 2. relocation gate ==="
make -f Makefile.libgloss check-reloc 2>&1 | sed 's/^/  /' || exit 1

echo
echo "=== 3. which members differ (want exactly isatty.o) ==="
printf "  installed %s b, built %s b\n" "$(stat -c%s $INST)" "$(stat -c%s $R/libglosswos.a)"
make -f Makefile.libgloss verify 2>&1 | sed 's/^/  /'
echo "  (non-zero exit BY DESIGN)"

echo
echo "=== 4. index guard ==="
I=/mnt/d/tmp/enotty-idx; rm -rf $I; mkdir -p $I
( cd $I && $BU/ppc-amigaos-ar x "$R/libglosswos.a" )
mem=$($BU/ppc-amigaos-ar t "$R/libglosswos.a" | wc -l)
fmt=$(for f in $I/*; do $BU/ppc-amigaos-objdump -f "$f" 2>/dev/null; done | grep -c 'file format')
bad=0
for f in $I/*; do
  $BU/ppc-amigaos-objdump -f "$f" 2>/dev/null | grep -q elf32-powerpc || {
    bad=$((bad+1)); echo "  NON-ELF $(basename $f)"; }
done
printf "  members %s, objdump read %s, non-ELF %s\n" "$mem" "$fmt" "$bad"
[ "$mem" = "$fmt" ] && [ "$bad" = 0 ] || { echo "  STOP"; exit 1; }
printf "  index has 'T _isatty': %s\n" \
  "$($BU/ppc-amigaos-nm --defined-only "$R/libglosswos.a" 2>/dev/null | grep -cw 'T _isatty')"

echo
echo "=== 5. stage ==="
rm -rf $STAGE; mkdir -p $STAGE
cp "$R/libglosswos.a" "$STAGE/libglosswos.a" || exit 1
SZ=$(stat -c%s $STAGE/libglosswos.a)
printf "  %s  %s b\n" "$STAGE/libglosswos.a" "$SZ"

mkdir -p "$W"; cd "$W" || exit 1
LIBS="-L$STAGE -L/gg/ppc-warpos/newlib/lib -L/gg/ppc-warpos/lib"
START="/mnt/d/tmp/wosstart/wosstart68k.o /gg/ppc-warpos/lib/startupwos.o"
TAIL="-lm -lgccwos -lglosswos -lcwos -lglosswos -lgccwos /gg/ppc-warpos/lib/end.o"

echo
echo "=== 6. compile and link einvalprobe3.exe (same source as probe 2) ==="
if ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -Wall -Wextra \
     -DLIBGLOSS_SIZE="\"$SZ bytes\"" -c "$T/einvalprobe2.c" -o ep3.o 2>ep3.err; then
  printf "  ep3.o %s b, warnings %s\n" "$(stat -c%s ep3.o)" "$(grep -ci warning ep3.err)"
else
  echo "  COMPILE FAILED:"; head -24 ep3.err | sed 's/^/      /'; exit 1
fi
if $LD -s -o einvalprobe3.exe $START ep3.o $LIBS $TAIL 2>ep3l.err; then
  printf "  einvalprobe3.exe %s b, undefined %s, reloc errors %s\n" \
    "$(stat -c%s einvalprobe3.exe)" "$(grep -ci undefined ep3l.err)" \
    "$(grep -ci 'not supported\|out of range' ep3l.err)"
else
  echo "  LINK FAILED:"; head -24 ep3l.err | sed 's/^/      /'; exit 1
fi
printf "  _isatty came from: "
$LD -y _isatty -o /dev/null $START ep3.o $LIBS $TAIL 2>&1 \
  | grep -i 'definition of _isatty$' | head -1 | sed 's|.*: /|/|'

echo
echo "=== 7. deliver ==="
cp einvalprobe3.exe "$DL/einvalprobe3.exe" || exit 1
printf "  %s  %s b\n" "$DL/einvalprobe3.exe" "$(stat -c%s $DL/einvalprobe3.exe)"
echo "  /gg NOT touched by this script"
