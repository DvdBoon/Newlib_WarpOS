#!/bin/sh
W=/home/dennis/bu-ppc
cd $W || exit 1

# Same identity the user's warpcollect repo uses, set LOCAL to this repo only.
NAME=$(git -C /home/dennis/warpcollect config --local user.name)
MAIL=$(git -C /home/dennis/warpcollect config --local user.email)
if [ -z "$NAME" ] || [ -z "$MAIL" ]; then
  echo "ABORT: could not read the identity from warpcollect"; exit 1
fi
git config --local user.name "$NAME"
git config --local user.email "$MAIL"
echo "identity set locally to: $(git config --local user.name)"

# Functional commit first: put the DEBUG_AMIGA line back to commented.
if [ "$(sed -n '78p' bfd/amigaoslink.c)" != "#define DEBUG_AMIGA 1" ]; then
  echo "ABORT: line 78 unexpected:"; sed -n '78p' bfd/amigaoslink.c; exit 1
fi
sed -i '78s|.*|/*#define DEBUG_AMIGA 1*/|' bfd/amigaoslink.c

git add -A
git commit -q -F - <<'MSG'
Add powerpc-amigaos: emit hunk executables from ELF PowerPC objects

GNU ld can now link gcc's ELF32 PowerPC objects straight into an AmigaOS
hunk executable carrying its own load-time relocations, with no elf2exe2
or elf2exe3 conversion step.  Verified on WarpOS hardware: a -nostdlib
-mrelocatable test program loads, runs and returns its expected exit
code (87), exercising a relocated .got2 entry, a .data read and a
relocated pointer dereference.

bfd/amigaos.c
  Accept bfd_arch_powerpc in amiga_set_arch_mach, default the
  architecture to powerpc:common, skip .comment/.gnu.attributes when
  writing load files, and seek to 0 before writing the load-file header
  (bfd_tell was 25 there, which put the header 25 bytes into the file).

bfd/config.bfd, ld/configure.tgt, ld/emulparams/amiga.sh, gas/configure.tgt
  A powerpc*-*-amigaos* target reusing the amiga emulation with
  ARCH=powerpc.  aout_amiga_vec stays in the selvecs because
  amigaos.c's find_nearest_line and amigaoslink.c's final_link call into
  it.  The gas entry only lets the tree configure; it does not provide a
  working PowerPC assembler for this target.

bfd/bfd.c
  bfd_get_relocated_section_contents dispatches on the input bfd's
  vector, so ELF inputs reached generic BFD, which keeps output
  relocations only for a partial link - and a partial link ELF->amiga is
  refused outright by ld.  Route every input through the output's
  implementation when writing amiga.

bfd/amigaoslink.c
  Let ELF inputs select amiga_perform_reloc.  Translate the two
  relocation types a -mrelocatable object contains, R_PPC_ADDR32 and
  R_PPC_REL32, onto the same-width amiga howtos, and refuse the rest by
  name rather than misapplying them: the switch compares against the H_*
  values of libamiga.h, where the ELF type numbers collide (ADDR16_LO is
  4 = H_PC8, ADDR16_HA is 6 = H_PC32, REL24 is 10 = H_SD32).  Record
  compressed_size for ELF sections too, without which insert_long_jumps
  swapped the bfd_malloc buffer for bfd_alloc pool memory that the caller
  then free()d.  Add the reloc addend in the same-section PC-relative
  case, which -mrelocatable's GOT setup depends on, being a same-section
  REL32 to .got2+0x7ff0.

ld/scripttempl/amiga.sc
  Place .startup first so a 68k stub becomes hunk 0, and fold
  .init/.fini/.eh_frame into .text.  Put .got2 inside .text: LoadSeg
  places each hunk independently, so a PC-relative code-to-GOT reference
  only survives if both ends share a hunk.  Move the LinkerDB
  assignments inside .data, since an assignment outside an output section
  yields an absolute symbol, which amiga_perform_reloc resolves in place
  with no relocation - leaving the 68k stub to load a link-time constant
  into r2.

Known limitation: a link against the prebuilt WarpOS C libraries still
refuses their ADDR16_HA/ADDR16_LO/REL24 relocations, and currently does
so without failing the link.

Co-Authored-By: Claude Opus 5 <noreply@anthropic.com>
MSG
echo "commit 1 exit: $?"

# Then the debug enable, on its own.
sed -i '78s|.*|#define DEBUG_AMIGA 1|' bfd/amigaoslink.c
git add -A
git commit -q -F - <<'MSG'
Enable DEBUG_AMIGA in amigaoslink.c

The file shipped with its define commented out, and nothing #includes
it - it builds as its own object - so amigaos.c's DEBUG_AMIGA never
reached it and all 59 DPRINT calls in the file expanded to nothing.
Anything instrumenting this file needs this on, or the probes are
silently compiled away.

Co-Authored-By: Claude Opus 5 <noreply@anthropic.com>
MSG
echo "commit 2 exit: $?"

echo
echo "##### log #####"
git log --oneline -4
echo
echo "##### working tree #####"
git status --short
echo "(clean if nothing listed above)"
echo
echo "##### what each commit touched #####"
git show --stat --format="%h %s" HEAD~1 | head -14
echo
git show --stat --format="%h %s" HEAD | head -6
