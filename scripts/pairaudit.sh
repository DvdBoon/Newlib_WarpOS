#!/bin/sh
# Per-file tally of resource acquire/release calls, to spot Open/UnLock-style
# mismatches and error paths that leak.
R=/mnt/d/tmp/Newlib_WarpOS-git/libgloss

echo "##### files that mix Open/Close with Lock/UnLock #####"
printf "  %-18s %5s %5s %5s %5s %5s %5s %5s %5s\n" file Open Close Lock UnLock OpenFL GetDP FreeDP DupLk
for f in $R/*.c; do
  b=$(basename "$f")
  o=$(grep -c "[^_a-zA-Z]Open[[:space:]]*(" "$f")
  c=$(grep -c "[^_a-zA-Z]Close[[:space:]]*(" "$f")
  l=$(grep -c "[^_a-zA-Z]Lock[[:space:]]*(" "$f")
  u=$(grep -c "[^_a-zA-Z]UnLock[[:space:]]*(" "$f")
  ofl=$(grep -c "OpenFromLock[[:space:]]*(" "$f")
  g=$(grep -c "GetDeviceProc[[:space:]]*(" "$f")
  fd=$(grep -c "FreeDeviceProc[[:space:]]*(" "$f")
  d=$(grep -c "DupLock[[:space:]]*(" "$f")
  tot=$((o+c+l+u+ofl+g+fd+d))
  [ "$tot" = "0" ] && continue
  printf "  %-18s %5s %5s %5s %5s %5s %5s %5s %5s" "$b" "$o" "$c" "$l" "$u" "$ofl" "$g" "$fd" "$d"
  # flag the shapes worth reading
  flag=""
  [ "$o" -gt 0 ] && [ "$c" = "0" ] && flag="$flag OPEN-WITHOUT-CLOSE"
  [ "$u" -gt 0 ] && [ "$l" = "0" ] && [ "$ofl" = "0" ] && [ "$d" = "0" ] && flag="$flag UNLOCK-WITHOUT-LOCK"
  [ "$g" != "$fd" ] && flag="$flag GETDP!=FREEDP"
  printf "%s\n" "$flag"
done

echo
echo "##### AllocDosObject / FreeDosObject balance #####"
for f in $R/*.c; do
  a=$(grep -c "AllocDosObject" "$f"); fr=$(grep -c "FreeDosObject" "$f")
  [ "$a" = "0" ] && [ "$fr" = "0" ] && continue
  printf "  %-18s alloc %s  free %s%s\n" "$(basename $f)" "$a" "$fr" \
    "$([ "$a" != "$fr" ] && echo '   <== UNBALANCED')"
done

echo
echo "##### AllocVecPPC / FreeVecPPC and malloc/free balance #####"
for f in $R/*.c; do
  a=$(grep -c "AllocVecPPC\|AllocPooledPPC" "$f"); fr=$(grep -c "FreeVecPPC\|FreePooledPPC" "$f")
  [ "$a" = "0" ] && [ "$fr" = "0" ] && continue
  printf "  %-18s alloc %s  free %s\n" "$(basename $f)" "$a" "$fr"
done
