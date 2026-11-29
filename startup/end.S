/* Terminator object for the WarpOS startup's four lists.
 *
 * startupwos.c:94-107 opens .init with __initlist, .fini with __exitlist,
 * .ctors with __ctrslist and .dtors with __dtrslist.  This object closes
 * each of them with zeros, and is linked last via the warpup spec's
 * *endfile:.
 *
 * Reproduces the stock /gg/ppc-warpos/lib/end.o (2000-03-28, 874 bytes)
 * section for section: .init 8 zero bytes, .fini 8, .ctors 4, .dtors 4,
 * no relocations.  Built through --specs=warpup so the ELF header carries
 * the relocatable flag the stock object lacks.
 */

	.section .init,"ax",@progbits
	.long 0
	.long 0

	.section .fini,"ax",@progbits
	.long 0
	.long 0

	.section .ctors,"a",@progbits
	.long 0

	.section .dtors,"a",@progbits
	.long 0
