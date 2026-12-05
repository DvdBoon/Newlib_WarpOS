#!/bin/sh
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/wos-libs/sdl
B=/mnt/d/tmp/wos-libs/sdlbuild
A=/gg/ppc-warpos/newlib/lib/libSDL.a
cd $S || exit 1
CC="ppc-morphos-gcc --specs=warpup"
CF="-O2 -mrelocatable -fomit-frame-pointer -maltivec"
INC="-I. -Iinclude -Iinclude/SDL -I/gg/ppc-warpos/os-includeppc -I/gg/ppc-warpos/include"
DEF="-DNO_AMIGADEBUG -DWARPOS -DSDL_ALTIVEC_COPY -DSDL_ALTIVEC_BLITTERS"

echo "=== 1. the file that failed ==="
rm -f $B/SDL_cgxwm.o
$CC $CF $INC $DEF -c video/amigaos/SDL_cgxwm.c -o $B/SDL_cgxwm.o 2> $B/w.log
if [ -f $B/SDL_cgxwm.o ]; then
  printf "  SDL_cgxwm.o  %s b   HA %s LO %s   warnings %s\n" "$(stat -c%s $B/SDL_cgxwm.o)" \
    "$(ppc-morphos-objdump -r $B/SDL_cgxwm.o | grep -c ADDR16_HA)" \
    "$(ppc-morphos-objdump -r $B/SDL_cgxwm.o | grep -c ADDR16_LO)" \
    "$(grep -c warning $B/w.log)"
else
  printf "  STILL FAILS\n"; grep -m3 Error $B/w.log | sed 's/^/      /'; exit 1
fi

echo
echo "=== 2. the struct's layout is unchanged: offsets and size ==="
cat > $B/off.c <<'EOF'
#pragma pack(push,2)
#include <exec/types.h>
#include <exec/interrupts.h>
#pragma pack(pop)
char a[1 - 2*(sizeof(struct Interrupt) != 22)];
char b[1 - 2*(__builtin_offsetof(struct Interrupt, is_Node.ln_Name) != 10)];
char c[1 - 2*(__builtin_offsetof(struct Interrupt, is_Code) != 18)];
EOF
$CC -O2 -I/gg/ppc-warpos/os-includeppc -c $B/off.c -o $B/off.o 2> $B/off.log
printf "  sizeof 22, ln_Name at 10, is_Code at 18: %s\n" \
  "$([ -f $B/off.o ] && echo CONFIRMED || echo 'NOT as asserted')"
[ -f $B/off.o ] || grep -m2 error $B/off.log | sed 's/^/      /'

echo
echo "=== 3. build the archive: 56 PPC + 3 68k ==="
rm -f $B/libSDL.a
# the 68k ones are the vlink-wrapped .go files
ppc-morphos-ar rc $B/libSDL.a $B/*.o $B/SDL_cgxwm_68k.go $B/SDL_amigaevents_68k.go $B/SDL_wait_68k.go 2>/dev/null
# drop the probe objects that are not part of the library
ppc-morphos-ar d $B/libSDL.a off.o c.o cgxwm_norel.o pt.o z.o ztest.o t.o 2>/dev/null
ppc-morphos-ranlib $B/libSDL.a
printf "  libSDL.a %s b, %s members   (installed: %s b, %s members)\n" \
  "$(stat -c%s $B/libSDL.a)" "$(ppc-morphos-ar t $B/libSDL.a | wc -l)" \
  "$(stat -c%s $A)" "$(ppc-morphos-ar t $A | wc -l)"

echo
echo "=== 4. THE NUMBER ==="
printf "  ADDR16_HA %s   ADDR16_LO %s   (installed 1260 / 1709)\n" \
  "$(ppc-morphos-readelf -r $B/libSDL.a 2>/dev/null | grep -c R_PPC_ADDR16_HA)" \
  "$(ppc-morphos-readelf -r $B/libSDL.a 2>/dev/null | grep -c R_PPC_ADDR16_LO)"

echo
echo "=== 5. symbols: nothing lost against the installed archive ==="
ppc-morphos-nm $B/libSDL.a 2>/dev/null | awk '$2=="T"{print $3}' | sort -u > $B/new.T
ppc-morphos-nm $A 2>/dev/null | awk '$2=="T"{print $3}' | sort -u > $B/old.T
printf "  T symbols %s (installed %s)   LOST %s   gained %s\n" \
  "$(wc -l < $B/new.T)" "$(wc -l < $B/old.T)" \
  "$(comm -23 $B/old.T $B/new.T | wc -l)" "$(comm -13 $B/old.T $B/new.T | wc -l)"
comm -23 $B/old.T $B/new.T | head -12 | sed 's/^/      LOST: /'

echo
echo "=== 6. and the three 68k entry points are in there ==="
for s in InputHandler GetMessages68k Wait68k; do
  printf "  %-18s %s\n" "$s" "$(ppc-morphos-nm $B/libSDL.a 2>/dev/null | grep -w "$s" | head -2 | tr '\n' ' ')"
done
