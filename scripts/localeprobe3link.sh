#!/bin/sh
# Link localeprobe3.exe and lualoc1.exe against the NEW libcwos.a, staged so
# its -L comes first.  /gg is not written.  `ld -y setlocale` proves which
# archive supplied it -- and the symbol name is checked against nm first,
# because an earlier -y on a guessed name (_isatty) matched nothing and
# printed an empty line that looked like a pass.
set -u
export PATH=$PATH:/gg/bin
BU=/home/dennis/bu-ppc-install/bin
LD=$BU/ppc-amigaos-ld
R=/mnt/d/tmp/Newlib_WarpOS-git
T=$R/tests
STAGE=/mnt/d/tmp/localefix-lib
B=/mnt/d/tmp/wos-libs/lua/build
W=/mnt/d/tmp/localefix-build
DL=/mnt/d/Downloads/lua-5.5.1-tests

echo "=== 1. stage the new libc ==="
rm -rf $STAGE; mkdir -p $STAGE
cp "$R/libcwos.a" "$STAGE/libcwos.a" || exit 1
SZ=$(stat -c%s $STAGE/libcwos.a)
printf "  %s  %s b\n" "$STAGE/libcwos.a" "$SZ"
printf "  symbols in the index: setlocale=%s __loadlocale=%s\n" \
  "$($BU/ppc-amigaos-nm --defined-only $STAGE/libcwos.a 2>/dev/null | grep -cw 'T setlocale')" \
  "$($BU/ppc-amigaos-nm --defined-only $STAGE/libcwos.a 2>/dev/null | grep -cw 'T __loadlocale')"

mkdir -p "$W"; cd "$W" || exit 1
LIBS="-L$STAGE -L$B -L/gg/ppc-warpos/newlib/lib -L/gg/ppc-warpos/lib"
START="/mnt/d/tmp/wosstart/wosstart68k.o /gg/ppc-warpos/lib/startupwos.o"
TAIL="-lm -lgccwos -lglosswos -lcwos -lglosswos -lgccwos /gg/ppc-warpos/lib/end.o"

echo
echo "=== 2. localeprobe3.exe ==="
if ppc-morphos-gcc --specs=warpup -O2 -mrelocatable -Wall -Wextra \
     -DLIBGLOSS_SIZE="\"libc $SZ b\"" -c "$T/localeprobe3.c" -o lp3.o 2>lp3.err; then
  printf "  lp3.o %s b, warnings %s\n" "$(stat -c%s lp3.o)" "$(grep -ci warning lp3.err)"
else
  echo "  COMPILE FAILED:"; head -20 lp3.err | sed 's/^/      /'; exit 1
fi
if $LD -s -o localeprobe3.exe $START lp3.o $LIBS $TAIL 2>lp3l.err; then
  printf "  localeprobe3.exe %s b, undefined %s, reloc errors %s\n" \
    "$(stat -c%s localeprobe3.exe)" "$(grep -ci undefined lp3l.err)" \
    "$(grep -ci 'not supported\|out of range' lp3l.err)"
else
  echo "  LINK FAILED:"; head -20 lp3l.err | sed 's/^/      /'; exit 1
fi
printf "  setlocale came from: "
$LD -y setlocale -o /dev/null $START lp3.o $LIBS $TAIL 2>&1 \
  | grep -i 'definition of setlocale$' | head -1 | sed 's|.*: /|/|'

echo
echo "=== 3. lualoc1.exe, for the suite ==="
if $LD -s -o lualoc1.exe $START $B/lua_main.o $LIBS -llua $TAIL 2>lual.err; then
  printf "  lualoc1.exe %s b, undefined %s, reloc errors %s\n" \
    "$(stat -c%s lualoc1.exe)" "$(grep -ci undefined lual.err)" \
    "$(grep -ci 'not supported\|out of range' lual.err)"
else
  echo "  LINK FAILED:"; head -20 lual.err | sed 's/^/      /'; exit 1
fi
printf "  setlocale came from: "
$LD -y setlocale -o /dev/null $START $B/lua_main.o $LIBS -llua $TAIL 2>&1 \
  | grep -i 'definition of setlocale$' | head -1 | sed 's|.*: /|/|'

echo
echo "=== 4. deliver ==="
for f in localeprobe3.exe lualoc1.exe; do
  cp $f "$DL/$f" || exit 1
  printf "  %s  %s b\n" "$DL/$f" "$(stat -c%s $DL/$f)"
done
echo "  /gg NOT touched"
