#!/bin/sh
# Some scripts use the tree only for -I$NB/targ-include; others use
# $NB/libc/<dir> as a working directory for compiling newlib's own files.
# Patching NB blindly would make the second kind fail silently if rl-build has
# a different layout.
LL=/mnt/d/tmp/newlib-ll-build
RL=/mnt/d/tmp/newlib-rl-build

echo "=== the directories the scripts reach into ==="
for d in targ-include libc libc/stdio libc/stdlib libc/reent libc/string \
         libc/signal libc/time newlib; do
  printf "  %-18s ll: %-7s rl: %-7s\n" "$d" \
    "$([ -d $LL/$d ] && echo yes || echo NO)" \
    "$([ -d $RL/$d ] && echo yes || echo NO)"
done

echo
echo "=== do both trees hold a built libc.a, and are the stdio objects there? ==="
for t in $LL $RL; do
  printf "  %s\n" "$t"
  printf "      libc.a           %s\n" \
    "$(find $t -name libc.a 2>/dev/null | head -1 | sed "s|$t/||" || echo none)"
  printf "      stdio objects    %s\n" \
    "$(ls -1 $t/libc/stdio/*.o 2>/dev/null | wc -l)"
  printf "      newlib.h         %s\n" \
    "$(grep -q '#define _RETARGETABLE_LOCKING' $t/targ-include/newlib.h 2>/dev/null && echo 'locking ON' || echo 'locking off')"
done

echo
echo "=== how many scripts reference the tree, and in which role ==="
inc=0; work=0
for f in /mnt/d/tmp/*.sh; do
  grep -q 'newlib-ll-build' "$f" 2>/dev/null || continue
  if grep -q 'newlib-ll-build/libc\|newlib-ll-build/newlib' "$f" 2>/dev/null; then
    work=$((work+1))
  else
    inc=$((inc+1))
  fi
done
printf "  include-path only: %s\n" "$inc"
printf "  reach into libc/ : %s\n" "$work"
printf "  total            : %s\n" "$((inc+work))"
