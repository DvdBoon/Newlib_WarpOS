#!/bin/sh
# MEMORY.md was stale about fdopen and right about printf. Five newlib sources
# in this repo produce objects and were changed by campaign commits:
#   printf.c  openr.c  fdopen.c  getenv_r.c  setenv_r.c
# (reent.h is a header, no object.) Verify each against its archive member the
# same way: build with newlib's own flags, strip, compare. Do not trust a note
# for any of them.
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
R=/mnt/d/tmp/Newlib_WarpOS-git/newlib
B=/mnt/d/tmp/newlib-rl-build/libc
NL=/gg/ppc-warpos/newlib/lib
K=/mnt/d/tmp/nlverify
rm -rf $K; mkdir -p $K

DEFS='-DPACKAGE_NAME="newlib" -DPACKAGE_TARNAME="newlib" -DPACKAGE_VERSION="3.2.0" -DPACKAGE_BUGREPORT="" -DPACKAGE_URL=""'
BASE='-fno-builtin -DMISSING_SYSCALL_NAMES -DHAVE_INIT_FINI --specs=warpup -O2 -mrelocatable -DMALLOC_PROVIDED'

printf "  %-12s %-6s %-9s %-9s %s\n" FILE dir mine-strip member VERDICT
for spec in "printf stdio" "openr reent" "fdopen stdio" \
            "getenv_r stdlib" "setenv_r stdlib"; do
  b=$(echo $spec | cut -d' ' -f1)
  d=$(echo $spec | cut -d' ' -f2)
  src=$R/$d/$b.c
  if [ ! -f "$src" ]; then
    printf "  %-12s %-6s %s\n" "$b" "$d" "no source in the repo"
    continue
  fi
  ( cd $B/$d && ppc-morphos-gcc $DEFS -I$R/$d -I. -I$S/newlib/libc/$d $BASE \
      -c $src -o $K/$b.o ) > $K/$b.log 2>&1
  if [ ! -f $K/$b.o ]; then
    printf "  %-12s %-6s %s\n" "$b" "$d" "DID NOT BUILD (see $K/$b.log)"
    grep 'error:' $K/$b.log | head -2 | sed 's/^/        /'
    continue
  fi
  ppc-morphos-strip --strip-debug $K/$b.o 2>/dev/null
  ppc-morphos-ar p $NL/libcwos.a lib_a-$b.o > $K/$b.inst.o 2>/dev/null
  ms=$(stat -c%s $K/$b.o)
  is=$([ -s $K/$b.inst.o ] && stat -c%s $K/$b.inst.o || echo ABSENT)
  if [ "$is" = "ABSENT" ]; then
    v="NO SUCH MEMBER in libcwos.a"
  elif cmp -s $K/$b.o $K/$b.inst.o; then
    v="INSTALLED"
  else
    v="NOT INSTALLED (member differs)"
  fi
  printf "  %-12s %-6s %-9s %-9s %s\n" "$b" "$d" "$ms" "$is" "$v"
done

echo
echo "=== for any that differ, what the member imports vs mine ==="
for b in printf openr fdopen getenv_r setenv_r; do
  [ -f $K/$b.o ] || continue
  cmp -s $K/$b.o $K/$b.inst.o && continue
  echo "  --- $b ---"
  ppc-morphos-nm --undefined-only $K/$b.o 2>/dev/null | awk '{print $NF}' | sort > $K/$b.mine.nm
  ppc-morphos-nm --undefined-only $K/$b.inst.o 2>/dev/null | awk '{print $NF}' | sort > $K/$b.inst.nm
  diff $K/$b.inst.nm $K/$b.mine.nm | sed 's/^/      /'
done
