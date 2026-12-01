#!/bin/sh
K=/mnt/d/tmp/glosswarn
for w in -Wchar-subscripts -Wtype-limits -Wimplicit-fallthrough= -Wsign-compare \
         -Wunused-variable -Wpointer-sign -Wunused-but-set-parameter; do
  n=$(grep -c -- "\[$w\]" $K/all.log)
  [ "$n" = "0" ] && continue
  printf "=== %s (%s) ===\n" "$w" "$n"
  grep -- "\[$w\]" $K/all.log | sed 's#.*/libgloss/#  #'
  echo
done
echo "=== the one non-idiomatic -Wparentheses ==="
grep -- "\[-Wparentheses\]" $K/all.log | grep -v "assignment used as truth value" | sed 's#.*/libgloss/#  #'
echo
echo "=== -Wunused-parameter, for completeness ==="
grep -- "\[-Wunused-parameter\]" $K/all.log | sed 's#.*/libgloss/#  #'
