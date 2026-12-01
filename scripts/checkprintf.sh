#!/bin/sh
# The stale sentence claimed fdopen was NOT installed and printf WAS. The
# fdopen half was wrong. Check the printf half the same way, by reading the
# archive rather than the note.
#
# a992b95 changed printf.c's .init/.fini registration from inline asm to the
# __hunkctor_* DATA form -- the same change cb249ce made in six libgloss files.
# The data form puts the pointer and priority in .init/.fini as .long pairs;
# the asm form emits them from an __asm__ statement. Both end up in those
# sections, so the discriminator is the SOURCE, compared object to member.
export PATH=/gg/bin:$PATH
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0
R=/mnt/d/tmp/Newlib_WarpOS-git/newlib
B=/mnt/d/tmp/newlib-rl-build/libc
NL=/gg/ppc-warpos/newlib/lib
K=/mnt/d/tmp/printfchk
rm -rf $K; mkdir -p $K

DEFS='-DPACKAGE_NAME="newlib" -DPACKAGE_TARNAME="newlib" -DPACKAGE_VERSION="3.2.0" -DPACKAGE_BUGREPORT="" -DPACKAGE_URL=""'
BASE='-fno-builtin -DMISSING_SYSCALL_NAMES -DHAVE_INIT_FINI --specs=warpup -O2 -mrelocatable -DMALLOC_PROVIDED'

( cd $B/stdio && ppc-morphos-gcc $DEFS -I$R/stdio -I. -I$S/newlib/libc/stdio $BASE \
    -c $R/stdio/printf.c -o $K/mine.o ) > $K/p.log 2>&1
printf "  build exit %s, %s b, errors %s\n" "$?" \
  "$([ -f $K/mine.o ] && stat -c%s $K/mine.o || echo NONE)" \
  "$(grep -c 'error:' $K/p.log)"
grep 'error:' $K/p.log | head -3 | sed 's/^/      /'
[ -f $K/mine.o ] || exit 1

ppc-morphos-ar p $NL/libcwos.a lib_a-printf.o > $K/inst.o 2>/dev/null
printf "  installed member %s b\n" "$(stat -c%s $K/inst.o 2>/dev/null || echo ABSENT)"
cp $K/mine.o $K/mine_s.o
ppc-morphos-strip --strip-debug $K/mine_s.o 2>/dev/null
printf "  my build stripped %s b\n" "$(stat -c%s $K/mine_s.o)"
cmp -s $K/mine_s.o $K/inst.o \
  && echo "  IDENTICAL -- printf.c's change IS installed" \
  || echo "  DIFFERS -- printf.c's change is NOT installed, or differs"

echo
echo "=== the .init/.fini sections, which a992b95's change is about ==="
for w in inst mine_s; do
  printf "  %-8s %s\n" "$w" \
    "$(ppc-morphos-objdump -h $K/$w.o 2>/dev/null | awk '$2==".init"||$2==".fini"{printf "%s=%s ", $2, $3}')"
done
echo
echo "=== and does either still use the inline-asm form? ==="
printf "  printf.c in the repo: __hunkctor hits %s, __asm__ .section hits %s\n" \
  "$(grep -c '__hunkctor' $R/stdio/printf.c)" \
  "$(grep -c '__asm__.*section' $R/stdio/printf.c)"
