#!/bin/sh
W=/home/dennis/bu-ppc
cd $W || exit 1

echo "##### pending #####"
git status --short
git diff --stat

git add -A
git commit -q -F - <<'MSG'
amigaos: apply PPC branch relocations (H_PC26)

A -mrelocatable object is full of 26-bit branches: a call across
translation units emits R_PPC_PLTREL24, and REL24 and LOCAL24PC appear
alongside it.  All three share H_PC26's field exactly -- size 4, bitsize
26, mask 0x03fffffc, pc-relative, signed overflow -- so they map onto it
rather than merely fitting.

H_PC26 was defined in libamiga.h and had a howto in amigaos.c, and the
writer handled it, but nothing ever applied one: it was absent from
amiga_perform_reloc's switch and so fell to the default arm.  Adding the
case alone is not enough, because my_add_to dispatches on
r->howto->size and never consults dst_mask: its size-4 path is a whole
word read-modify-write, which would overwrite a PPC instruction's opcode
and AA/LK bits.  So H_PC26 gets a masked path of its own -- read the
displacement under 0x03fffffc, sign-extend from bit 25, add, range-check
26 bits signed, write back preserving everything outside the mask.

Note the case label had to be placed carefully: "case H_PC8: /* pcrel */"
followed by "case H_PC32:" occurs in both amiga_perform_reloc and
aout_perform_reloc, distinguished only by /* fall through */ versus
// fall through on the preceding line.

Verified on WarpOS hardware.  A two-file -nostdlib -mrelocatable program
whose entry calls a function in the other unit links to a 2076-byte hunk
executable with relocation counts 2/4/1/1, the trace showing the branch
patched as "add_value (H_PC26, disp=56)", and returns 125 -- the value a
native build of the same sources returns.  The earlier single-file test
still links byte-identically and still returns 87.

Co-Authored-By: Claude Opus 5 <noreply@anthropic.com>
MSG
echo "commit exit: $?"

echo
echo "##### log #####"
git log --oneline -5
echo
echo "##### working tree #####"
git status --short
echo "(clean if nothing listed)"
echo
git show --stat --format="%h %s" HEAD | head -6
