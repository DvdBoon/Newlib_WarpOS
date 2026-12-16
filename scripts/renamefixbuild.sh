#!/bin/sh
# Build libglosswos.a with the rename.c ordering fix, then link the two test
# binaries against the BUILD archive -- NOT against /gg, which this script
# does not write.  A staging -L comes first on the link line and `ld -y`
# proves which archive actually supplied rename(), because a -L that is
# silently ignored is how this port has been burned before.
set -u
export PATH=$PATH:/gg/bin
BU=/home/dennis/bu-ppc-install/bin
LD=$BU/ppc-amigaos-ld
R=/mnt/d/tmp/Newlib_WarpOS-git
T=$R/tests
STAGE=/mnt/d/tmp/renamefix-lib
B=/mnt/d/tmp/wos-libs/lua/build
W=/mnt/d/tmp/renamefix-build
DL=/mnt/d/Downloads/lua-5.5.1-tests
INST=/gg/ppc-warpos/newlib/lib/libglosswos.a

echo "=== 1. build the archive from the repo ==="
cd "$R" || exit 1
make -f Makefile.libgloss all 2>&1 | tail -5 | sed 's/^/  /'

echo
echo "=== 2. relocation gate ==="
make -f Makefile.libgloss check-reloc 2>&1 | sed 's/^/  /' || exit 1

echo
echo "=== 3. which members differ from the installed archive ==="
printf "  installed %s b, built %s b\n" "$(stat -c%s $INST)" "$(stat -c%s $R/libglosswos.a)"
make -f Makefile.libgloss verify 2>&1 | sed 's/^/  /'
echo "  (a non-zero exit here is BY DESIGN: verify demands zero diffs)"

echo
echo "=== 4. archive index guard on the built archive ==="
I=/mnt/d/tmp/renamefix-idx; rm -rf $I; mkdir -p $I
( cd $I && $BU/ppc-amigaos-ar x "$R/libglosswos.a" )
bad=0
for f in $I/*; do
  $BU/ppc-amigaos-objdump -f "$f" 2>/dev/null | grep -q elf32-powerpc || {
    bad=$((bad+1)); echo "  NON-ELF $(basename $f)"; }
done
printf "  members %s, non-ELF %s\n" "$($BU/ppc-amigaos-ar t $R/libglosswos.a | wc -l)" "$bad"
printf "  index has 'T rename': %s   'T open': %s\n" \
  "$($BU/ppc-amigaos-nm --defined-only $R/libglosswos.a 2>/dev/null | grep -cw 'T rename')" \
  "$($BU/ppc-amigaos-nm --defined-only $R/libglosswos.a 2>/dev/null | grep -cw 'T open')"
[ "$bad" = 0 ] || { echo "  STOP"; exit 1; }

echo
echo "=== 5. stage it where the link finds it first ==="
rm -rf $STAGE; mkdir -p $STAGE
cp "$R/libglosswos.a" "$STAGE/libglosswos.a" || exit 1
SZ=$(stat -c%s $STAGE/libglosswos.a)
printf "  %s  %s b\n" "$STAGE/libglosswos.a" "$SZ"

mkdir -p "$W"; cd "$W" || exit 1
LIBS="-L$STAGE -L$B -L/gg/ppc-warpos/newlib/lib -L/gg/ppc-warpos/lib"

echo
echo "=== 6. compile renametest.c ==="
if ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -Wall -Wextra \
     -DLIBGLOSS_SIZE="\"$SZ bytes\"" -c "$T/renametest.c" -o renametest.o 2>rt.err; then
  printf "  renametest.o %s b, warnings %s\n" "$(stat -c%s renametest.o)" "$(grep -ci warning rt.err)"
  grep -i warning rt.err | head -10 | sed 's/^/      /'
else
  echo "  COMPILE FAILED:"; head -30 rt.err | sed 's/^/      /'; exit 1
fi

echo
echo "=== 7. link renametest1.exe ==="
if $LD -s -o renametest1.exe /mnt/d/tmp/wosstart/wosstart68k.o \
     /gg/ppc-warpos/lib/startupwos.o renametest.o \
     $LIBS -lm -lgccwos -lglosswos -lcwos -lglosswos -lgccwos \
     /gg/ppc-warpos/lib/end.o 2>rtl.err; then
  printf "  renametest1.exe %s b, undefined %s, reloc errors %s\n" \
    "$(stat -c%s renametest1.exe)" "$(grep -ci undefined rtl.err)" \
    "$(grep -ci 'not supported\|out of range' rtl.err)"
else
  echo "  LINK FAILED:"; head -30 rtl.err | sed 's/^/      /'; exit 1
fi
printf "  rename() came from: "
$LD -y rename -o /dev/null /mnt/d/tmp/wosstart/wosstart68k.o \
   /gg/ppc-warpos/lib/startupwos.o renametest.o \
   $LIBS -lm -lgccwos -lglosswos -lcwos -lglosswos -lgccwos \
   /gg/ppc-warpos/lib/end.o 2>&1 | grep -i 'definition of rename$' | head -1

echo
echo "=== 8. link luaren1.exe against the same staged archive ==="
if $LD -s -o luaren1.exe /mnt/d/tmp/wosstart/wosstart68k.o \
     /gg/ppc-warpos/lib/startupwos.o $B/lua_main.o \
     $LIBS -llua -lm -lgccwos -lglosswos -lcwos -lglosswos -lgccwos \
     /gg/ppc-warpos/lib/end.o 2>lr.err; then
  printf "  luaren1.exe %s b, undefined %s, reloc errors %s\n" \
    "$(stat -c%s luaren1.exe)" "$(grep -ci undefined lr.err)" \
    "$(grep -ci 'not supported\|out of range' lr.err)"
else
  echo "  LINK FAILED:"; head -30 lr.err | sed 's/^/      /'; exit 1
fi
printf "  rename() came from: "
$LD -y rename -o /dev/null /mnt/d/tmp/wosstart/wosstart68k.o \
   /gg/ppc-warpos/lib/startupwos.o $B/lua_main.o \
   $LIBS -llua -lm -lgccwos -lglosswos -lcwos -lglosswos -lgccwos \
   /gg/ppc-warpos/lib/end.o 2>&1 | grep -i 'definition of rename$' | head -1

echo
echo "=== 9. deliver ==="
cp renametest1.exe "$DL/renametest1.exe" || exit 1
cp luaren1.exe     "$DL/luaren1.exe"     || exit 1
printf "  %s  %s b\n" "$DL/renametest1.exe" "$(stat -c%s $DL/renametest1.exe)"
printf "  %s  %s b\n" "$DL/luaren1.exe"     "$(stat -c%s $DL/luaren1.exe)"
echo "  /gg NOT touched by this script"
