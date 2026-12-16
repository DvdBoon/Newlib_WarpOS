#!/bin/sh
# Build libglosswos.a with the /dev/null mapping (__stdiowin.c) AND the
# open.c Lock-failure retry, then link all three test binaries against the
# BUILD archive.  /gg is not written here.  One hardware run then covers:
#   devnulltest2 -- the new mapping, read included
#   renametest2  -- that the rename fix still holds (no regression from open.c)
#   luadev2      -- the Lua suite
set -u
export PATH=$PATH:/gg/bin
BU=/home/dennis/bu-ppc-install/bin
LD=$BU/ppc-amigaos-ld
R=/mnt/d/tmp/Newlib_WarpOS-git
T=$R/tests
STAGE=/mnt/d/tmp/devnull2-lib
B=/mnt/d/tmp/wos-libs/lua/build
W=/mnt/d/tmp/devnull2-build
DL=/mnt/d/Downloads/lua-5.5.1-tests
INST=/gg/ppc-warpos/newlib/lib/libglosswos.a

echo "=== 1. build the archive from the repo ==="
cd "$R" || exit 1
make -f Makefile.libgloss all 2>&1 | tail -3 | sed 's/^/  /'

echo
echo "=== 2. relocation gate ==="
make -f Makefile.libgloss check-reloc 2>&1 | sed 's/^/  /' || exit 1

echo
echo "=== 3. which members differ from the installed archive ==="
printf "  installed %s b, built %s b\n" "$(stat -c%s $INST)" "$(stat -c%s $R/libglosswos.a)"
make -f Makefile.libgloss verify 2>&1 | sed 's/^/  /'
echo "  (non-zero exit BY DESIGN; expect exactly __stdiowin.o and open.o)"

echo
echo "=== 4. archive index guard ==="
I=/mnt/d/tmp/devnull2-idx; rm -rf $I; mkdir -p $I
( cd $I && $BU/ppc-amigaos-ar x "$R/libglosswos.a" )
mem=$($BU/ppc-amigaos-ar t "$R/libglosswos.a" | wc -l)
fmt=$(for f in $I/*; do $BU/ppc-amigaos-objdump -f "$f" 2>/dev/null; done | grep -c 'file format')
bad=0
for f in $I/*; do
  $BU/ppc-amigaos-objdump -f "$f" 2>/dev/null | grep -q elf32-powerpc || {
    bad=$((bad+1)); echo "  NON-ELF $(basename $f)"; }
done
printf "  members %s, objdump read %s (equal?), non-ELF %s\n" "$mem" "$fmt" "$bad"
[ "$mem" = "$fmt" ] && [ "$bad" = 0 ] || { echo "  STOP"; exit 1; }
for s in __amigapath open rename; do
  printf "  index has 'T %-11s': %s\n" "$s" \
    "$($BU/ppc-amigaos-nm --defined-only "$R/libglosswos.a" 2>/dev/null | grep -cw "T $s")"
done

echo
echo "=== 5. stage ==="
rm -rf $STAGE; mkdir -p $STAGE
cp "$R/libglosswos.a" "$STAGE/libglosswos.a" || exit 1
SZ=$(stat -c%s $STAGE/libglosswos.a)
printf "  %s  %s b\n" "$STAGE/libglosswos.a" "$SZ"

mkdir -p "$W"; cd "$W" || exit 1
LIBS="-L$STAGE -L$B -L/gg/ppc-warpos/newlib/lib -L/gg/ppc-warpos/lib"
START="/mnt/d/tmp/wosstart/wosstart68k.o /gg/ppc-warpos/lib/startupwos.o"
TAIL="-lm -lgccwos -lglosswos -lcwos -lglosswos -lgccwos /gg/ppc-warpos/lib/end.o"

echo
echo "=== 6. compile and link the two C tests ==="
for n in devnulltest renametest; do
  if ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -Wall -Wextra \
       -DLIBGLOSS_SIZE="\"$SZ bytes\"" -c "$T/$n.c" -o $n.o 2>$n.err; then
    printf "  %-12s.o %6s b, warnings %s\n" "$n" "$(stat -c%s $n.o)" "$(grep -ci warning $n.err)"
    grep -i warning $n.err | head -6 | sed 's/^/      /'
  else
    echo "  COMPILE FAILED ($n):"; head -24 $n.err | sed 's/^/      /'; exit 1
  fi
done
for n in devnulltest renametest; do
  if $LD -s -o ${n}2.exe $START $n.o $LIBS $TAIL 2>$n.l.err; then
    printf "  %-16s %6s b, undefined %s, reloc errors %s\n" "${n}2.exe" \
      "$(stat -c%s ${n}2.exe)" "$(grep -ci undefined $n.l.err)" \
      "$(grep -ci 'not supported\|out of range' $n.l.err)"
  else
    echo "  LINK FAILED ($n):"; head -24 $n.l.err | sed 's/^/      /'; exit 1
  fi
done

echo
echo "=== 7. link luadev2.exe ==="
if $LD -s -o luadev2.exe $START $B/lua_main.o $LIBS -llua $TAIL 2>lua.l.err; then
  printf "  luadev2.exe %s b, undefined %s, reloc errors %s\n" \
    "$(stat -c%s luadev2.exe)" "$(grep -ci undefined lua.l.err)" \
    "$(grep -ci 'not supported\|out of range' lua.l.err)"
else
  echo "  LINK FAILED:"; head -24 lua.l.err | sed 's/^/      /'; exit 1
fi

echo
echo "=== 8. which archive supplied the two changed functions ==="
for sym in __amigapath open; do
  printf "  %-12s -> " "$sym"
  $LD -y $sym -o /dev/null $START devnulltest.o $LIBS $TAIL 2>&1 \
    | grep -i "definition of $sym\$" | head -1 | sed 's|.*: /|/|'
done

echo
echo "=== 9. deliver ==="
for f in devnulltest2.exe renametest2.exe luadev2.exe; do
  cp $f "$DL/$f" || exit 1
  printf "  %s  %s b\n" "$DL/$f" "$(stat -c%s $DL/$f)"
done
echo "  /gg NOT touched by this script"
