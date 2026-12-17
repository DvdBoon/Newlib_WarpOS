| 68k startup for WarpOS programs -- hunk 0, entered by AmigaDOS.
|
| Assemble:  m68k-amigaos-gcc -c -o wosstart68k.o wosstart68k.S
|            m68k-amigaos-objcopy --set-section-flags \
|                startup=contents,alloc,load,readonly,code wosstart68k.o
|
| GNU as port of the vasm original.  The port was verified byte-for-byte first:
| 416 section bytes identical to the vasm-built wosstart68k.o and a linked
| executable identical to one built with it.
|
| STARTUP 2.0 THEN REMOVED THE PP_StackSize WRITE, so it is no longer
| byte-identical.  The .Lclear loop below zeroes all 144 bytes of PPCArgs, and
| __ppc_stacksize was a longword that only elf2exe3 --stack ever wrote
| (elf2exe3/src/convert.c:933).  elf2exe3 is no longer in the chain --
| ppc-warpos-ld writes hunk directly -- so the longword was always 0 and the
| move stored 0 over an already-zero field.  0 is also the value WarpOS wants:
| elf2exe3/README.md:55 and src/convert.h:12 both say PP_StackSize 0 selects
| the WarpOS default.
|
| Anyone restoring elf2exe3 --stack must put __ppc_stacksize back, or the
| converter errors: "--stack needs a startup that defines __ppc_stacksize".
|
| THREE THINGS THIS FILE DEPENDS ON, each measured, not assumed:
|
|  1. The section MUST be named "startup".  ppc-warpos-ld's script has
|     ".startup : { *(startup) }" placed ahead of ".text", and that is what puts
|     this code at offset 0 of hunk 0.  A plain .text lands after it and the
|     entry point is wrong.
|
|  2. gas's amiga target decides CODE vs DATA by section NAME, not by flags --
|     every spelling of .section startup ("ax", "ax",@progbits, "x", "axr",
|     bare) comes out DATA, and only .text gives CODE.  A DATA hunk 0 writes
|     0x3EA (HUNK_DATA) where the original has 0x3E9 (HUNK_CODE) -- one byte in
|     the executable, at offset 44.  The objcopy above fixes it; do not drop it.
|
|  3. The constants are #defines, not .set.  gas emits a .set as a GLOBAL
|     ABSOLUTE symbol, and --strip-unneeded does not remove it, so names like
|     _LVOOpenLibrary would enter the link and could satisfy another object's
|     undefined reference.  cpp substitution creates no symbol at all.
|
| Branch sizes are explicit.  vasm optimises branch size; gas uses word
| displacements for forward references, which made the section 20 bytes longer
| until the eleven that fit were marked .s.  "bne .Ldone" is word in BOTH
| (displacement 0x84, out of 8-bit range) and must stay that way.
|
| Runs the PPC program with the register contract:
|   r3 (d0) = DOS argument line, newline at the end, no program name
|   r4 (d1) = PowerPCBase
|   r5 (a0) = WBStartup message, or 0 from the CLI
|   r6 (a1) = length of the argument line
|   r2 (a4) = _LinkerDB (page table + 0x8000)
| and returns the PPC r3 (PP_Regs[0]) as the exit code.
| On a Workbench start the program gets NIL: as input and output, so stdio
| works, and an empty argument line ("\n").
| Everything lives on the stack, so the program can be made resident.

#define _LVOForbid        -132
#define _LVOFindTask      -294
#define _LVOGetMsg        -372
#define _LVOReplyMsg      -378
#define _LVOWaitPort      -384
#define _LVOCloseLibrary  -414
#define _LVOOpenLibrary   -552
#define _LVOOpen          -30
#define _LVOClose         -36
#define _LVOWrite         -48
#define _LVOOutput        -60
#define _LVOSelectInput   -294
#define _LVOSelectOutput  -300
#define _LVORunPPC        -30

#define MODE_NEWFILE      1006
#define pr_MsgPort        92
#define pr_CLI            172

#define PP_CODE           0
#define PP_REGS           20
#define PP_SIZE           144

	.section startup

start:
	movem.l	%d2-%d7/%a2-%a6,-(%sp)
	move.l	%a0,%a2			| argument line
	move.l	%d0,%d2			| its length
	moveq	#20,%d7			| exit code if anything fails
	moveq	#0,%d3			| WBStartup message
	moveq	#0,%d4			| DOSBase (Workbench start only)
	moveq	#0,%d5			| NIL: handle
	move.l	(4).w,%a6

	sub.l	%a1,%a1
	jsr	_LVOFindTask(%a6)
	move.l	%d0,%a3
	tst.l	pr_CLI(%a3)
	bne.s	.Lcli
	lea	pr_MsgPort(%a3),%a0
	jsr	_LVOWaitPort(%a6)
	lea	pr_MsgPort(%a3),%a0
	jsr	_LVOGetMsg(%a6)
	move.l	%d0,%d3

	lea	.Ldosname(%pc),%a1	| NIL: as input and output
	moveq	#36,%d0
	jsr	_LVOOpenLibrary(%a6)
	move.l	%d0,%d4
	beq.s	.Lwbargs
	move.l	%d0,%a6
	lea	.Lnilname(%pc),%a0
	move.l	%a0,%d1
	move.l	#MODE_NEWFILE,%d2
	jsr	_LVOOpen(%a6)
	move.l	%d0,%d5
	beq.s	.Lwbargs
	move.l	%d5,%d1
	jsr	_LVOSelectInput(%a6)
	move.l	%d0,%d6			| old input
	move.l	%d5,%d1
	jsr	_LVOSelectOutput(%a6)
	move.l	%d0,%a4			| old output
.Lwbargs:
	move.l	(4).w,%a6
	lea	.Lemptyline(%pc),%a2	| no arguments from Workbench
	moveq	#1,%d2
.Lcli:
	lea	.Lppcname(%pc),%a1
	moveq	#14,%d0
	jsr	_LVOOpenLibrary(%a6)
	move.l	%d0,%a5
	tst.l	%d0
	bne.s	.Lrun

	tst.l	%d3			| no powerpc.library
	bne	.Ldone			| nowhere to print from Workbench
	lea	.Ldosname(%pc),%a1
	moveq	#0,%d0
	jsr	_LVOOpenLibrary(%a6)
	tst.l	%d0
	beq.s	.Ldone
	move.l	%d0,%a6
	jsr	_LVOOutput(%a6)
	move.l	%d0,%d1
	beq.s	.Lclosedos
	lea	.Lerrmsg(%pc),%a0
	move.l	%a0,%d2
	moveq	#.Lerrend-.Lerrmsg,%d3
	jsr	_LVOWrite(%a6)
	moveq	#0,%d3
.Lclosedos:
	move.l	%a6,%a1
	move.l	(4).w,%a6
	jsr	_LVOCloseLibrary(%a6)
	bra.s	.Ldone

.Lrun:
	lea	-PP_SIZE(%sp),%sp
	move.l	%sp,%a0
	moveq	#PP_SIZE/4-1,%d0
.Lclear:
	clr.l	(%a0)+
	dbf	%d0,.Lclear
	move.l	#_start,PP_CODE(%sp)
	move.l	%a2,PP_REGS+0*4(%sp)	| d0 -> r3
	move.l	%a5,PP_REGS+1*4(%sp)	| d1 -> r4
	move.l	%d3,PP_REGS+8*4(%sp)	| a0 -> r5
	move.l	%d2,PP_REGS+9*4(%sp)	| a1 -> r6
	move.l	#_LinkerDB,PP_REGS+12*4(%sp)	| a4 -> r2
	move.l	%sp,%a0
	move.l	%a5,%a6
	jsr	_LVORunPPC(%a6)
	tst.l	%d0			| PPERR_SUCCESS?
	bne.s	.Lfailed
	move.l	PP_REGS(%sp),%d7
.Lfailed:
	lea	PP_SIZE(%sp),%sp
	move.l	%a5,%a1
	move.l	(4).w,%a6
	jsr	_LVOCloseLibrary(%a6)

.Ldone:
	tst.l	%d5			| restore and close NIL:
	beq.s	.Lnonil
	move.l	%d4,%a6
	move.l	%d6,%d1
	jsr	_LVOSelectInput(%a6)
	move.l	%a4,%d1
	jsr	_LVOSelectOutput(%a6)
	move.l	%d5,%d1
	jsr	_LVOClose(%a6)
.Lnonil:
	tst.l	%d4
	beq.s	.Lnodos
	move.l	%d4,%a1
	move.l	(4).w,%a6
	jsr	_LVOCloseLibrary(%a6)
.Lnodos:
	tst.l	%d3
	beq.s	.Lexit
	move.l	(4).w,%a6
	jsr	_LVOForbid(%a6)		| reply after we can no longer run
	move.l	%d3,%a1
	jsr	_LVOReplyMsg(%a6)
.Lexit:
	move.l	%d7,%d0
	movem.l	(%sp)+,%d2-%d7/%a2-%a6
	rts

.Lppcname:
	.asciz	"powerpc.library"
.Ldosname:
	.asciz	"dos.library"
.Lnilname:
	.asciz	"NIL:"
.Lemptyline:
	.byte	10,0
.Lerrmsg:
	.ascii	"This program needs powerpc.library (WarpOS)\n"
.Lerrend:
	.even

	| THE SECTION SIZE MUST BE A MULTIPLE OF 16.  ppc-warpos-ld emits NO
	| HUNK_RELOC32 blocks at all when it is not -- silently, at rc=0 -- and
	| the executable then has nothing to relocate _start and _LinkerDB with.
	| Measured 17 Dec 2026 by padding this section: 416, 432, 448 and 464
	| bytes each give 4 relocation blocks; 404, 408, 412, 420, 424, 428 and
	| 440 each give 0.  Startup 1.1 only worked because it happened to be
	| exactly 416.  Makefile.startup asserts this; do not remove either.
	.balign	16
