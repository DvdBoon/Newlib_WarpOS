#!/bin/sh
export PATH=$PATH:/gg/bin
BU=/home/dennis/bu-ppc-install/bin
NEW=/mnt/d/tmp/wos-libs/sdl_mixer/build/libSDL_mixer.a
L=/gg/ppc-warpos/newlib/lib
W=/tmp/inst; rm -rf $W; mkdir -p $W/x

echo "=== 1. back up the 2020 archive ==="
if [ -e $L/libSDL_mixer.a.pre-fix ]; then
  echo "  .pre-fix already exists -- NOT overwriting it"; exit 1
fi
cp -p $L/libSDL_mixer.a $L/libSDL_mixer.a.pre-fix && \
  printf "  libSDL_mixer.a.pre-fix  %s b\n" "$(stat -c%s $L/libSDL_mixer.a.pre-fix)"

echo
echo "=== 2. install, and verify the index in the same breath ==="
cp $NEW $L/libSDL_mixer.a
printf "  installed %s b, %s members\n" "$(stat -c%s $L/libSDL_mixer.a)" \
  "$($BU/ppc-amigaos-ar t $L/libSDL_mixer.a | wc -l)"
( cd $W/x && $BU/ppc-amigaos-ar x $L/libSDL_mixer.a )
nonelf=0
for f in $W/x/*.o; do
  $BU/ppc-amigaos-objdump -f "$f" 2>/dev/null | grep -q elf32-powerpc || {
    nonelf=$((nonelf+1)); echo "    non-ELF: $f"; }
done
printf "  non-ELF members: %s\n" "$nonelf"
printf "  index symbols  : %s\n" \
  "$($BU/ppc-amigaos-nm --print-armap $L/libSDL_mixer.a 2>/dev/null | sed -n '/^Archive index:/,/^$/p' | grep -c ' in ')"
for s in Mix_OpenAudio Mix_LoadMUS_RW Mix_QuickLoad_RAW Mix_Linked_Version; do
  printf "    %-20s %s\n" "$s" \
    "$($BU/ppc-amigaos-nm --defined-only $L/libSDL_mixer.a 2>/dev/null | grep -cw $s)"
done

echo
echo "=== 3. step 7: relink the test from the INSTALLED archive ==="
T=/mnt/d/tmp/wos-libs/sdl_mixer/test
LIBS="-lSDL_mixer -lmad -lFLAC -lvorbisfile -lvorbis -logg -lmikmod -lSDL -lm -lgccwos -lglosswos -lcwos -lglosswos -lgccwos"
if $BU/ppc-amigaos-ld -s -o $W/mixsound_installed.exe \
     /mnt/d/tmp/wosstart/wosstart68k.o /gg/ppc-warpos/lib/startupwos.o $T/mixsound.o \
     -L$L -L/gg/ppc-warpos/lib $LIBS /gg/ppc-warpos/lib/end.o 2>$W/l.err; then
  printf "  relinked %s b\n" "$(stat -c%s $W/mixsound_installed.exe)"
  printf "  delivered %s b\n" "$(stat -c%s /mnt/d/Downloads/mixsound.exe)"
  if cmp -s $W/mixsound_installed.exe /mnt/d/Downloads/mixsound.exe; then
    echo "  BYTE-IDENTICAL to the binary that produced all four sounds"
  else
    echo "  DIFFERS from the delivered binary:"
    cmp -l $W/mixsound_installed.exe /mnt/d/Downloads/mixsound.exe | head -6 | sed 's/^/      /'
  fi
  printf "  ld -y: %s\n" \
    "$($BU/ppc-amigaos-ld -y Mix_OpenAudio -o /dev/null /mnt/d/tmp/wosstart/wosstart68k.o \
        /gg/ppc-warpos/lib/startupwos.o $T/mixsound.o -L$L -L/gg/ppc-warpos/lib $LIBS \
        /gg/ppc-warpos/lib/end.o 2>&1 | grep -i 'definition of' | head -1)"
else
  echo "  RELINK FAILED:"; head -10 $W/l.err | sed 's/^/      /'
fi
