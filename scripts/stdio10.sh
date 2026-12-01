#!/bin/sh
# Six members match an ll-build compile but not an rl-build one:
#   __stdiowin dirname getpass getpwnam popen times
# Two possible causes with opposite implications:
#   (a) the installed object was built with the ll header -- then the shipped
#       archive is a MIXTURE of locking configurations
#   (b) the installed object was built from OLDER SOURCE -- then the header is
#       irrelevant and the object is simply stale
# Compile each in BOTH trees and compare to the installed member. Only (a)
# gives an exact match against the ll build.
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
B=/mnt/d/tmp/libgloss-ll-build
R=/mnt/d/tmp/Newlib_WarpOS-git/libgloss
NL=/gg/ppc-warpos/newlib/lib
K=/mnt/d/tmp/stdio10
rm -rf $K; mkdir -p $K
cd $B || exit 1

FILES="__stdiowin dirname getpass getpwnam popen times execvp"

printf "  %-12s %-10s %-10s %-10s %s\n" FILE ll-build rl-build installed VERDICT
for b in $FILES; do
  for t in ll rl; do
    NB=/mnt/d/tmp/newlib-$t-build
    ppc-morphos-gcc --specs=warpup -O2 -mrelocatable \
      -I. -I$S/libgloss -I$NB/targ-include -I$S/newlib/libc/include \
      -c $R/$b.c -o $K/$b.$t.o > /dev/null 2>&1
    [ -f $K/$b.$t.o ] && ppc-morphos-strip --strip-debug $K/$b.$t.o 2>/dev/null
  done
  ppc-morphos-ar p $NL/libglosswos.a $b.o > $K/$b.inst.o 2>/dev/null

  sll=$([ -f $K/$b.ll.o ] && stat -c%s $K/$b.ll.o || echo -)
  srl=$([ -f $K/$b.rl.o ] && stat -c%s $K/$b.rl.o || echo -)
  si=$([ -s $K/$b.inst.o ] && stat -c%s $K/$b.inst.o || echo -)

  v="neither: the SOURCE differs too"
  cmp -s $K/$b.ll.o $K/$b.inst.o && v="matches ll -> built with the OLD header"
  cmp -s $K/$b.rl.o $K/$b.inst.o && v="matches rl -> header is fine"
  printf "  %-12s %-10s %-10s %-10s %s\n" "$b" "$sll" "$srl" "$si" "$v"
done

echo
echo "=== do any of the six use a stdio macro that can expand to a lock? ==="
for b in $FILES; do
  n=$(grep -cE "\b(getc|putc|getchar|putchar|feof|ferror|clearerr|fileno)[[:space:]]*\(" $R/$b.c 2>/dev/null)
  printf "  %-12s %s\n" "$b.c" "$n"
done
echo "  (those macros wrap _newlib_flockfile_* when retargetable locking is ON)"
