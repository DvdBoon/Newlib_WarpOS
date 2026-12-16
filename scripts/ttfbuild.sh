#!/bin/sh
export PATH=/gg/bin:$PATH
BU=/home/dennis/bu-ppc-install/bin
S=/mnt/d/tmp/wos-libs/sdl_ttf/SDL_ttf-2.0.11
FT=/mnt/d/tmp/wos-libs/freetype/freetype-2.15.0/include
G=/gg/ppc-warpos
cd $S || exit 1

echo "=== what SDL_ttf.c includes ==="
grep -n '^#include' SDL_ttf.c | sed 's/^/  /'

echo
echo "=== where SDL.h lives (the note says lowercase sdl/) ==="
ls -d $G/include/sdl $G/include/SDL 2>/dev/null | sed 's/^/  /'
ls $G/include/sdl/SDL.h $G/include/sdl/SDL_version.h 2>/dev/null | sed 's/^/  /'
grep -h 'SDL_MAJOR_VERSION\|SDL_MINOR_VERSION\|SDL_PATCHLEVEL' $G/include/sdl/SDL_version.h 2>/dev/null | head -3 | sed 's/^/  installed SDL headers say: /'

echo
echo "=== freetype 2.15.0 headers present? ==="
printf "  %s : %s\n" "$FT" "$([ -d $FT ] && echo yes || echo MISSING)"
ls $FT/ft2build.h 2>/dev/null | sed 's/^/  /'

echo
echo "=== build, against the NEW freetype headers and the installed SDL ones ==="
CF="--specs=warpup -O2 -mrelocatable -fomit-frame-pointer"
INC="-I$G/include/sdl -I$FT -I$G/os-includeppc -I$G/include"
rm -f SDL_ttf.o
ppc-morphos-gcc $CF $INC -c SDL_ttf.c -o SDL_ttf.o 2> b.log
printf "  object: %s   warnings %s   errors %s\n" \
  "$([ -f SDL_ttf.o ] && stat -c'%s b' SDL_ttf.o || echo FAILS)" \
  "$(grep -c 'warning:' b.log)" "$(grep -cE ' error:' b.log)"
grep -E ' error:' b.log | head -8 | sed 's/^/      /'
grep 'warning:' b.log | head -6 | sed 's/^/      /'
[ -f SDL_ttf.o ] || exit 1

echo
echo "=== archive and HA/LO ==="
rm -f libSDL_ttf.a
$BU/ppc-amigaos-ar rc libSDL_ttf.a SDL_ttf.o && $BU/ppc-amigaos-ranlib libSDL_ttf.a
printf "  libSDL_ttf.a %s b, %s member(s), HA %s LO %s   (installed: 24846 b, 28/30)\n" \
  "$(stat -c%s libSDL_ttf.a)" "$($BU/ppc-amigaos-ar t libSDL_ttf.a | wc -l)" \
  "$($BU/ppc-amigaos-objdump -r libSDL_ttf.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$($BU/ppc-amigaos-objdump -r libSDL_ttf.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"

echo
echo "=== step 4: exports against the installed archive ==="
$BU/ppc-amigaos-nm $G/newlib/lib/libSDL_ttf.a 2>/dev/null | awk '$2=="T"||$2=="D"||$2=="B"{print $3}' | sort -u > /tmp/t.old
$BU/ppc-amigaos-nm libSDL_ttf.a 2>/dev/null | awk '$2=="T"||$2=="D"||$2=="B"{print $3}' | sort -u > /tmp/t.new
printf "  installed %s exports, rebuilt %s   lost %s   gained %s\n" \
  "$(wc -l < /tmp/t.old)" "$(wc -l < /tmp/t.new)" \
  "$(comm -23 /tmp/t.old /tmp/t.new | wc -l)" "$(comm -13 /tmp/t.old /tmp/t.new | wc -l)"
comm -23 /tmp/t.old /tmp/t.new | sed 's/^/      lost: /'
