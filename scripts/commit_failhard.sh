#!/bin/sh
W=/home/dennis/bu-ppc
cd $W || exit 1

echo "##### what is pending #####"
git status --short
echo
git diff --stat

git add -A
git commit -q -F - <<'MSG'
amigaos: fail the link when a relocation cannot be expressed in hunk

A relocation the hunk format has no equivalent for was reported and then
ignored, so ld wrote an output file with the fixup missing and exited 0.
Linking the test program against the prebuilt WarpOS C libraries printed
557 refusals (159 R_PPC_ADDR16_HA, 253 R_PPC_ADDR16_LO, 145 R_PPC_REL24)
and still produced a 36568-byte "executable".

Every goto error_return in this switch is commented out, and the
default arm reports with a raw fprintf, which does not reach BFD's error
handler at all.  Even going through it would not be enough: ld's handler
(ldmain.c:255) clears config.make_executable only under
--fatal-warnings, and ldmain.c:1017 is what turns that into a non-zero
exit.

Report through _bfd_link_reloc_status_error and return NULL, which fails
default_indirect_link_order and so the link, independently of that
option.  Gated to ELF inputs: the commented-out gotos appear deliberate
for m68k, where a link may rely on continuing past a bad relocation, and
that behaviour is unchanged.

The library link now gives exit 1, no output file, and stops at the
first refusal.  The -nostdlib -mrelocatable test program is unaffected
and still links byte-identically to the binary verified on WarpOS
hardware.

Co-Authored-By: Claude Opus 5 <noreply@anthropic.com>
MSG
echo "commit exit: $?"

echo
echo "##### log #####"
git log --oneline -4
echo
echo "##### working tree #####"
git status --short
echo "(clean if nothing listed)"
echo
git show --stat --format="%h %s" HEAD | head -8
