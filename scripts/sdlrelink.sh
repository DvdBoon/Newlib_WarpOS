#!/bin/sh
# Relink the libSDL test programs against the INSTALLED archive.
#
# THE PLAIN ARCHIVE LINK IS ENOUGH.  Earlier recipes added
#     -b amiga <the three _68k.o> -b default
# to the command line because on 3 Dec 2026 the hunk members inside libSDL.a
# would not resolve: 3 undefined, 0 _68k members pulled.  Re-measured 6 Dec:
#
#   checkkeys WITHOUT -b amiga : ld exit 0, 0 undefined, 497444 b
#   checkkeys WITH    -b amiga : ld exit 0, 0 undefined, 498024 b
#   ld -M in both cases lists SDL_amigaevents_68k.o, SDL_cgxwm_68k.o and
#   SDL_wait_68k.o, so the members come in from the archive either way
#
# and hardware-verified for the Wait68k path: wavbrk-noamiga-481314, linked
# with no -b amiga, played sample.wav through AHI and stopped on `break` --
# "Ctrl-C seen after 6709 ms, 36 callbacks", rc 128.  36 x 8192 b at 44100 b/s
# is 6.69 s, matching the elapsed time.
#
# NOT verified at runtime with the simplified link: GetMessages68k and
# InputHandler, the event-path symbols.  They resolve (the map shows their
# members pulled) but audio does not exercise them; that needs checkkeys run
# by hand, because it only reports when keys are pressed.
#
# WHAT CHANGED between 3 and 6 Dec is NOT established.  The binutils patches
# are the obvious candidate and that is a guess, so if a link ever comes back
# with 3 undefined _68k symbols, put the -b amiga form back and re-measure
# rather than assuming this script is wrong.
set -e
PATH=/gg/bin:$PATH
export PATH
BU=/home/dennis/bu-ppc-install/bin
S=/mnt/d/tmp/wos-libs/sdl
B=/mnt/d/tmp/wos-libs/sdltest
G=/gg/ppc-warpos
LD=$BU/ppc-amigaos-ld
A=${1:-$G/newlib/lib/libSDL.a}

cd $B
printf "archive: %s (%s b)\n\n" "$A" "$(stat -c%s $A)"

fail=0
for t in checkkeys testwm wavbrk ahitest delaytest; do
  [ -f $t.o ] || { printf "  %-11s no object, skipped\n" "$t"; continue; }
  rm -f $t.relink
  set +e
  $LD -s -o $t.relink /mnt/d/tmp/wosstart/wosstart68k.o $G/lib/startupwos.o $t.o \
     "$A" -L$G/newlib/lib -L$G/lib \
     -lgccwos -lm -lglosswos -lcwos -lglosswos -lgccwos $G/lib/end.o 2> $t.relinklog
  rc=$?
  set -e
  # `grep -c` exits 1 on a count of 0, which under set -e would abort the
  # script exactly when the link SUCCEEDED.  || true keeps the count.
  u=$(grep -c 'undefined reference' $t.relinklog || true)
  r=$(grep -c 'no equivalent for ELF reloc' $t.relinklog || true)
  printf "  %-11s ld=%s %9s b  undefined=%-3s reloc-err=%-3s first4=%s\n" \
    "$t" "$rc" "$([ -f $t.relink ] && stat -c%s $t.relink || echo '-')" "$u" "$r" \
    "$([ -f $t.relink ] && od -An -tx1 -N4 $t.relink | tr -d ' ' || echo '-')"
  if [ "$u" != "0" ] || [ "$r" != "0" ] || [ ! -f $t.relink ]; then
    fail=$((fail+1))
    grep -o "undefined reference to \`[A-Za-z_0-9.]*'" $t.relinklog | sort -u | sed 's/^/        /'
  fi
done
printf "\nfailures: %s\n" "$fail"
[ "$fail" = "0" ]
