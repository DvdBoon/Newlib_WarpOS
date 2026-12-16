#!/bin/sh
# Relink iotest and scantest against the INSTALLED /gg, which now carries all
# five of today's changes.  NOTHING IS INSTALLED BY THIS SCRIPT -- it only
# reads the two /gg archives and writes .exe files to Downloads.  The index
# verification below is run anyway, because these are the archives being
# linked against and a bad index would produce a bad binary.
set -u
export PATH=$PATH:/gg/bin
BU=/home/dennis/bu-ppc-install/bin
LD=$BU/ppc-amigaos-ld
T=/mnt/d/tmp/Newlib_WarpOS-git/tests
W=/mnt/d/tmp/regress-build
DL=/mnt/d/Downloads/lua-5.5.1-tests
AG=/gg/ppc-warpos/newlib/lib/libglosswos.a
AC=/gg/ppc-warpos/newlib/lib/libcwos.a
SG=$(stat -c%s $AG); SC=$(stat -c%s $AC)

echo "=== 0. verify the symbol index of both archives being linked against ==="
X=/mnt/d/tmp/regress-idx; rm -rf $X; mkdir -p $X/g $X/c
( cd $X/g && $BU/ppc-amigaos-ar x "$AG" )
( cd $X/c && $BU/ppc-amigaos-ar x "$AC" )
bad=0
for f in $X/g/* $X/c/*; do
  $BU/ppc-amigaos-objdump -f "$f" 2>/dev/null | grep -q elf32-powerpc || {
    bad=$((bad+1)); echo "  non-ELF: $f"; }
done
printf "  libglosswos.a %s members, libcwos.a %s members, non-ELF %s\n" \
  "$($BU/ppc-amigaos-ar t $AG | wc -l)" "$($BU/ppc-amigaos-ar t $AC | wc -l)" "$bad"
for s in rename open isatty; do
  printf "  nm libglosswos.a -w 'T %-9s': %s\n" "$s" \
    "$($BU/ppc-amigaos-nm --defined-only $AG 2>/dev/null | grep -cw "T $s")"
done
for s in setlocale strtod localeconv; do
  printf "  nm libcwos.a     -w 'T %-9s': %s\n" "$s" \
    "$($BU/ppc-amigaos-nm --defined-only $AC 2>/dev/null | grep -cw "T $s")"
done
[ "$bad" = 0 ] || { echo "  STOP: a member is not ELF"; exit 1; }

mkdir -p "$W"; cd "$W" || exit 1
START="/mnt/d/tmp/wosstart/wosstart68k.o /gg/ppc-warpos/lib/startupwos.o"
LIBS="-L/gg/ppc-warpos/newlib/lib -L/gg/ppc-warpos/lib"
TAIL="-lm -lgccwos -lglosswos -lcwos -lglosswos -lgccwos /gg/ppc-warpos/lib/end.o"

echo
printf "=== 1. build, stamped libgloss %s b + libc %s b ===\n" "$SG" "$SC"
for pair in "iotest:iotest3" "scantest:scantest2"; do
  src=${pair%%:*}; out=${pair##*:}
  if ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -Wall \
       -DLIBGLOSS_SIZE="\"$SG b + libc $SC b\"" \
       -c "$T/$src.c" -o $src.o 2>$src.err; then
    printf "  %-9s.o %6s b, warnings %s\n" "$src" "$(stat -c%s $src.o)" "$(grep -ci warning $src.err)"
    grep -i warning $src.err | head -6 | sed 's/^/      /'
  else
    echo "  COMPILE FAILED ($src):"; head -24 $src.err | sed 's/^/      /'; exit 1
  fi
  if $LD -s -o $out.exe $START $src.o $LIBS $TAIL 2>$src.l.err; then
    printf "  %-13s %6s b, undefined %s, reloc errors %s\n" "$out.exe" \
      "$(stat -c%s $out.exe)" "$(grep -ci undefined $src.l.err)" \
      "$(grep -ci 'not supported\|out of range' $src.l.err)"
  else
    echo "  LINK FAILED ($src):"; head -24 $src.l.err | sed 's/^/      /'; exit 1
  fi
done

echo
echo "=== 2. which archive supplied today's changed functions ==="
for sym in rename open isatty setlocale; do
  printf "  %-10s -> " "$sym"
  $LD -y $sym -o /dev/null $START iotest.o $LIBS $TAIL 2>&1 \
    | grep -i "definition of $sym\$" | head -1 | sed 's|.*/newlib/lib/|/gg .../|'
done

echo
echo "=== 3. deliver ==="
for f in iotest3.exe scantest2.exe; do
  cp $f "$DL/$f" || exit 1
  printf "  %s  %s b\n" "$DL/$f" "$(stat -c%s $DL/$f)"
done
