#!/bin/sh
# ============================================================================
# libgloss_rebuild.sh -- THE canonical rebuild of libglosswos.a.
#
# Replaces libgloss_build.sh (NB=newlib-rel-build) and the NB=newlib-rl-build
# used by sigmaskbuild.sh and its siblings, which disagreed with each other.
# Measured 1 Dec 2026 against the installed archive
# /gg/ppc-warpos/newlib/lib/libglosswos.a (228802 b, 106 members):
#
#   every source from the REPO, targ-include from newlib-rel-build
#       -> 104 of 105 members byte-identical; execvp.o the only differ
#   execvp.o: assert embeds __FILE__, so the repo path puts 20 more bytes in
#       .rodata.str1.4 (0xb6 vs 0xa2).  -ffile-prefix-map rewrites it.
#   lockwos.c: does NOT COMPILE against rel -- it is the only libgloss source
#       using a retarget-lock macro and needs _RETARGETABLE_LOCKING, which
#       only newlib-rl-build/targ-include/newlib.h defines (7302 b; rel is
#       7308).  Built against rl it is byte-identical to the member.
#
# So: rel for everything, rl for lockwos.c alone.  Nothing else differs.
# Builds and VERIFIES; installs nothing.
# ============================================================================
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
REL=/mnt/d/tmp/newlib-rel-build      # targ-include for 105 of the 106
RL=/mnt/d/tmp/newlib-rl-build        # targ-include for lockwos.c only
B=/mnt/d/tmp/libgloss-ll-build       # cwd: holds the config.h the sources need
R=/mnt/d/tmp/Newlib_WarpOS-git       # the sources, which are the authority
A=/gg/ppc-warpos/newlib/lib/libglosswos.a
W=/mnt/d/tmp/lgrebuild; rm -rf $W; mkdir -p $W/obj $W/mem

INC_REL="-I. -I$S/libgloss -I$REL/targ-include -I$S/newlib/libc/include"
INC_RL="-I.  -I$S/libgloss -I$RL/targ-include  -I$S/newlib/libc/include"
# make the repo path produce the __FILE__ string the installed objects carry
MAP="-ffile-prefix-map=$R/libgloss=$S/libgloss/warpos"

[ -f $B/config.h ] || { echo "FATAL: no config.h in $B -- libgloss sources include it"; exit 2; }

echo "##### 1. compile #####"
n=0; fail=0
for f in $R/libgloss/*.c; do
  b=$(basename $f .c); n=$((n+1))
  case "$b" in
    lockwos) ( cd $B && ppc-morphos-gcc --specs=warpup -O2 -mrelocatable $INC_RL $MAP -c $f -o $W/obj/$b.o ) > $W/obj/$b.log 2>&1 ;;
    *)       ( cd $B && ppc-morphos-gcc --specs=warpup -O2 -mrelocatable $INC_REL $MAP -c $f -o $W/obj/$b.o ) > $W/obj/$b.log 2>&1 ;;
  esac
  [ -f $W/obj/$b.o ] || { fail=$((fail+1)); printf "  FAILED %s\n" "$b.c"; head -3 $W/obj/$b.log | sed 's/^/      /'; }
done
printf "  %s sources, %s failed, %s warning lines\n" "$n" "$fail" "$(cat $W/obj/*.log | grep -c 'warning:')"
[ "$fail" = 0 ] || exit 1

echo
echo "##### 2. relocations must be 0/0 -- the point of the whole campaign #####"
HA=$(for o in $W/obj/*.o; do ppc-morphos-readelf -r $o 2>/dev/null; done | grep -c R_PPC_ADDR16_HA)
LO=$(for o in $W/obj/*.o; do ppc-morphos-readelf -r $o 2>/dev/null; done | grep -c R_PPC_ADDR16_LO)
printf "  HA=%s LO=%s\n" "$HA" "$LO"
[ "$HA" = 0 ] && [ "$LO" = 0 ] || { echo "  NOT RELOCATABLE - stopping"; exit 1; }

echo
echo "##### 3. every object vs its member in the installed archive #####"
# the archive is stripped as a whole, so compare a stripped copy
cd $W/mem && ppc-morphos-ar x $A
same=0; diff=0; nomem=0
: > $W/differs.txt
for o in $W/obj/*.o; do
  b=$(basename $o)
  cp $o $W/s_$b && ppc-morphos-strip --strip-debug $W/s_$b
  if [ -f "$W/mem/$b" ]; then
    if cmp -s $W/s_$b $W/mem/$b; then same=$((same+1)); else diff=$((diff+1)); echo "$b" >> $W/differs.txt; fi
  else nomem=$((nomem+1)); echo "NO-MEMBER $b" >> $W/differs.txt; fi
done
printf "  BYTE-IDENTICAL %s   differ %s   not in the archive %s   (archive has %s members)\n" \
  "$same" "$diff" "$nomem" "$(ppc-morphos-ar t $A | wc -l)"
[ -s $W/differs.txt ] && sed 's/^/    /' $W/differs.txt

echo
echo "##### 4. the two features we agreed on must be present #####"
printf "  lockwos.o defines __retarget_lock_* : %s of 10\n" \
  "$(ppc-morphos-nm $W/obj/lockwos.o 2>/dev/null | grep -c ' T __retarget_lock')"
printf "  rl newlib.h _RETARGETABLE_LOCKING   : %s\n" \
  "$(grep -c '^#define _RETARGETABLE_LOCKING' $RL/targ-include/newlib.h)"
printf "  rl newlib.h _WANT_IO_LONG_LONG      : %s\n" \
  "$(grep -c '^#define _WANT_IO_LONG_LONG' $RL/targ-include/newlib.h)"

echo
if [ "$diff" = 0 ] && [ "$nomem" -le 1 ]; then
  echo "  RESULT: this script reproduces the installed archive."
else
  echo "  RESULT: $diff member(s) not reproduced -- see the list above."
fi
