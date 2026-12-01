#!/bin/sh
# "ll" and "rl" are probably different configure flags, not versions:
# libgcc-warpos-rebuild-state records --enable-newlib-io-long-long as
# load-bearing for the %lld support that was hardware-proven, and
# _RETARGETABLE_LOCKING is what distinguishes rl. Switching NB on one macro
# could trade a correct one for a broken one, so diff the whole config.
I=/gg/ppc-warpos/newlib/include/newlib.h
LL=/mnt/d/tmp/newlib-ll-build/targ-include/newlib.h
RL=/mnt/d/tmp/newlib-rl-build/targ-include/newlib.h
REL=/mnt/d/tmp/newlib-rel-build/targ-include/newlib.h

echo "=== sizes ==="
for f in $I $LL $RL $REL; do
  printf "  %-54s %s b\n" "$f" "$(stat -c%s $f 2>/dev/null || echo absent)"
done

echo
echo "=== INSTALLED vs ll-build (the tree I have been using) ==="
diff $I $LL | sed 's/^/  /'
echo "  (blank = identical)"

echo
echo "=== INSTALLED vs rl-build ==="
diff $I $RL | sed 's/^/  /'
echo "  (blank = identical)"

echo
echo "=== INSTALLED vs rel-build ==="
diff $I $REL | sed 's/^/  /'
echo "  (blank = identical)"

echo
echo "=== the flags that matter, side by side ==="
printf "  %-34s %-12s %-12s %-12s %-12s\n" MACRO INSTALLED ll rl rel
for m in _RETARGETABLE_LOCKING _WANT_IO_LONG_LONG _WANT_IO_LONG_DOUBLE \
         _WANT_IO_C99_FORMATS _WANT_REENT_SMALL _MB_CAPABLE \
         _WANT_IO_POS_ARGS _HAVE_LONG_DOUBLE _NEWLIB_VERSION; do
  a=$(grep -E "(define|undef)[[:space:]]+$m\b" $I 2>/dev/null | head -1 \
      | grep -q "define" && echo ON || echo off)
  b=$(grep -E "(define|undef)[[:space:]]+$m\b" $LL 2>/dev/null | head -1 \
      | grep -q "define" && echo ON || echo off)
  c=$(grep -E "(define|undef)[[:space:]]+$m\b" $RL 2>/dev/null | head -1 \
      | grep -q "define" && echo ON || echo off)
  d=$(grep -E "(define|undef)[[:space:]]+$m\b" $REL 2>/dev/null | head -1 \
      | grep -q "define" && echo ON || echo off)
  printf "  %-34s %-12s %-12s %-12s %-12s\n" "$m" "$a" "$b" "$c" "$d"
done
