/* libamigawos test for the native-hunk gcc/ld route (no elf2exe2/elf2exe3).
 *
 * Nine blocks, each printed as it completes so that a fault in a later one
 * still leaves the earlier results on screen.  Returns the bitmask + 128
 * so the Shell RC carries the result.
 *
 * Covers in particular:
 *   block 6  - BeginIO with the stack deliberately dirtied first, which is
 *              the direct test of the beginio.c PP_Flags fix: before it,
 *              PP_Flags took whatever was on the stack, and PPF_ASYNC is
 *              bit 0 (powerpc.h:102).
 *   block 7  - ArgArrayInit with argc==1, the argarray.c fix.
 *   block 9  - whether an absolute symbol survives the hunk route, which
 *              decides how sysconst.c should be written.
 */

#pragma pack(push,2)
#include <exec/types.h>
#include <exec/memory.h>
#include <exec/io.h>
#include <exec/ports.h>
#include <exec/lists.h>
#include <devices/timer.h>
#include <dos/dos.h>
#include <proto/exec.h>
#include <proto/dos.h>
#include <powerpc/powerpc.h>
#include <powerpc/powerpc_protos.h>
#pragma pack(pop)

#include <stdio.h>
#include <string.h>

/* Take the declarations from the SDK's own header rather than retyping
 * them, so that this build also checks the library against it.  That is
 * how the RangeRand return-type mismatch turned up: alib_protos.h:66 says
 * UWORD and rangerand.c said ULONG. */
#pragma pack(push,2)
#include <clib/alib_protos.h>
#pragma pack(pop)

/* RangeSeed is the one thing alib_protos.h does not declare. */
extern ULONG RangeSeed;

/* block 9: absolute symbols from absprobe.S */
extern void *probe_absexec;

/* block 10: the library's own absolute symbols, from sysconst.S.  Only the
 * addresses of the chipset ones are checked - nothing dereferences them. */
extern void  *AbsExecBase;	/* absolute 4        */
extern UBYTE  custom;		/* absolute 0xdff000 */
extern UBYTE  ciaa;		/* absolute 0xbfe001 */
extern UBYTE  ciab;		/* absolute 0xbfd000 */

/* bases the startup does not supply */
struct Library *IconBase = NULL;
struct Library *GfxBase  = NULL;

#define BIT(n) (1UL << (n))

/* ------------------------------------------------------------------ */
/* a 1/50s clock, good enough for the sub-second waits below          */

static ULONG ticks(void)
{
	struct DateStamp ds;

	DateStamp(&ds);
	return (ULONG)ds.ds_Minute * 3000UL + (ULONG)ds.ds_Tick;
}

static ULONG elapsed_ms(ULONG t0)
{
	ULONG t1 = ticks();

	if (t1 < t0)			/* midnight, or the minute rolled */
		return 0;
	return (t1 - t0) * 20UL;	/* 50 ticks per second */
}

/* Fill the stack region BeginIO is about to use with 0xFF, so that an
 * unzeroed PP_Flags would certainly have PPF_ASYNC (bit 0) set.  This is
 * what makes block 6 a real test of the fix rather than a coin toss. */
static void dirty_stack(void)
{
	volatile ULONG junk[256];
	int i;

	for (i = 0; i < 256; i++)
		junk[i] = 0xFFFFFFFFUL;
}

/* ------------------------------------------------------------------ */

int main(int argc, char **argv)
{
	ULONG flags = 0;

	printf("libamigawos test  argc=%ld argv[0]=%s\n",
	       (long)argc, (argc > 0 && argv && argv[0]) ? argv[0] : "(none)");

	/* --- 1. FastRand, against values worked out from the source --- */
	{
		ULONG a = FastRand(1);		 /* 1<<1, no xor      */
		ULONG b = FastRand(0);		 /* 0, then xor       */
		ULONG c = FastRand(0x80000000UL);/* <<1 = 0, then xor */
		int ok = (a == 2UL) && (b == 0x1d872b41UL) && (c == 0x1d872b41UL);

		printf("fastrand   %08lx %08lx %08lx  %s\n",
		       (unsigned long)a, (unsigned long)b, (unsigned long)c,
		       ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(0);
	}

	/* --- 2. RangeRand stays inside the range and does vary --- */
	{
		ULONG i, distinct = 0;
		UWORD r, first;		/* alib_protos.h:66 returns UWORD */
		int inrange = 1;

		RangeSeed = 1;
		first = RangeRand(100);
		for (i = 0; i < 1000; i++) {
			r = RangeRand(100);
			if (r >= 100)
				inrange = 0;
			if (r != first)
				distinct = 1;
		}
		printf("rangerand  first=%lu inrange=%d varies=%lu  %s\n",
		       (unsigned long)first, inrange, (unsigned long)distinct,
		       (inrange && distinct) ? "ok" : "WRONG");
		if (inrange && distinct)
			flags |= BIT(1);
	}

	/* --- 3. CreatePort / DeletePort --- */
	{
		struct MsgPort *port = CreatePort((STRPTR)"awostest.port", 0);
		int ok = 0;

		if (port) {
			struct MsgPort *found;

			Forbid();
			found = FindPort((STRPTR)"awostest.port");
			Permit();

			ok = (port->mp_Node.ln_Type == NT_MSGPORT)
			  && (port->mp_Flags == PA_SIGNAL)
			  && (port->mp_SigTask == (struct Task *)FindTask(NULL))
			  && (port->mp_MsgList.lh_Head ==
			      (struct Node *)&port->mp_MsgList.lh_Tail)
			  && (found == port);

			printf("createport type=%d flags=%d sig=%d listed=%d  %s\n",
			       (int)port->mp_Node.ln_Type, (int)port->mp_Flags,
			       (int)port->mp_SigBit, (int)(found == port),
			       ok ? "ok" : "WRONG");
			DeletePort(port);
		} else {
			printf("createport returned NULL  WRONG\n");
		}
		if (ok)
			flags |= BIT(2);
	}

	/* --- 4. CreateExtIO / DeleteExtIO --- */
	{
		struct MsgPort *port = CreatePort(NULL, 0);
		int ok = 0;

		if (port) {
			struct IORequest *io =
			    CreateExtIO(port, sizeof(struct timerequest));

			if (io) {
				ok = (io->io_Message.mn_Node.ln_Type == NT_REPLYMSG)
				  && (io->io_Message.mn_ReplyPort == port)
				  && (io->io_Message.mn_Length ==
				      sizeof(struct timerequest));
				printf("createio   type=%d port=%d len=%d  %s\n",
				       (int)io->io_Message.mn_Node.ln_Type,
				       (int)(io->io_Message.mn_ReplyPort == port),
				       (int)io->io_Message.mn_Length,
				       ok ? "ok" : "WRONG");
				DeleteExtIO(io);
			} else {
				printf("createio   returned NULL  WRONG\n");
			}
			DeletePort(port);
		}
		if (ok)
			flags |= BIT(3);
	}

	/* --- 5. TimeDelay actually waits --- */
	{
		ULONG t0 = ticks();
		LONG  rc = TimeDelay(UNIT_VBLANK, 1, 0);
		ULONG ms = elapsed_ms(t0);
		int ok = (rc == 0) && (ms >= 800) && (ms <= 1400);

		printf("timedelay  rc=%ld waited %lu ms  %s\n",
		       (long)rc, (unsigned long)ms, ok ? "ok" : "WRONG");
		if (ok)
			flags |= BIT(4);
	}

	/* --- 6. BeginIO, with the stack dirtied first (the PP_Flags fix) --- */
	{
		struct MsgPort *port = CreatePort(NULL, 0);
		int ok = 0;

		if (port) {
			struct timerequest *tr = (struct timerequest *)
			    CreateExtIO(port, sizeof(struct timerequest));

			if (tr) {
				if (!OpenDevice((STRPTR)TIMERNAME, UNIT_MICROHZ,
						&tr->tr_node, 0)) {
					ULONG t0;

					tr->tr_node.io_Command = TR_ADDREQUEST;
					tr->tr_time.tv_secs  = 0;
					tr->tr_time.tv_micro = 400000;

					dirty_stack();
					t0 = ticks();
					BeginIO(&tr->tr_node);
					WaitIO(&tr->tr_node);
					{
						ULONG ms = elapsed_ms(t0);

						ok = (tr->tr_node.io_Error == 0)
						  && (ms >= 250) && (ms <= 900);
						printf("beginio    err=%d waited %lu ms  %s\n",
						       (int)tr->tr_node.io_Error,
						       (unsigned long)ms,
						       ok ? "ok" : "WRONG");
					}
					CloseDevice(&tr->tr_node);
				} else {
					printf("beginio    OpenDevice failed  WRONG\n");
				}
				DeleteExtIO((struct IORequest *)tr);
			}
			DeletePort(port);
		}
		if (ok)
			flags |= BIT(5);
	}

	/* --- 7. ArgArrayInit with argc==1 (the argarray.c fix) --- */
	{
		int ok = 0;

		if (argc < 1) {
			printf("argarray   argc=%ld, skipped\n", (long)argc);
		} else if (!(IconBase = OpenLibrary((STRPTR)"icon.library", 36))) {
			printf("argarray   icon.library would not open  WRONG\n");
		} else {
			STRPTR *tt = ArgArrayInit(argc, (CONST_STRPTR *)argv);
			STRPTR s;
			LONG   n;

			if (tt) {
				s = ArgString((CONST_STRPTR *)tt,
					      (CONST_STRPTR)"NOSUCHTOOLTYPE",
					      (CONST_STRPTR)"fallback");
				n = ArgInt((CONST_STRPTR *)tt,
					   (CONST_STRPTR)"NOSUCHTOOLTYPE", 42);
				ok = s && !strcmp((char *)s, "fallback") && (n == 42);
				printf("argarray   tt=%p str=\"%s\" int=%ld  %s\n",
				       (void *)tt, s ? (char *)s : "(null)",
				       (long)n, ok ? "ok" : "WRONG");
			} else {
				printf("argarray   returned NULL for argc=%ld  WRONG\n",
				       (long)argc);
			}
			ArgArrayDone();
			CloseLibrary(IconBase);
			IconBase = NULL;
		}
		if (ok)
			flags |= BIT(6);
	}

	/* --- 8. waitbeam returns --- */
	{
		int ok = 0;

		if (!(GfxBase = OpenLibrary((STRPTR)"graphics.library", 36))) {
			printf("waitbeam   graphics.library would not open  WRONG\n");
		} else {
			ULONG t0 = ticks();

			waitbeam(0);		/* must return at once */
			waitbeam(100);		/* must return this frame */
			{
				ULONG ms = elapsed_ms(t0);

				ok = (ms <= 200);
				printf("waitbeam   returned after %lu ms  %s\n",
				       (unsigned long)ms, ok ? "ok" : "WRONG");
			}
			CloseLibrary(GfxBase);
			GfxBase = NULL;
		}
		if (ok)
			flags |= BIT(7);
	}

	/* --- 9. does an absolute symbol survive the hunk route? --- */
	{
		ULONG addr = (ULONG)&probe_absexec;
		void *viaabs = probe_absexec;
		void *real   = (void *)SysBase;
		int ok = (addr == 4UL) && (viaabs == real);

		printf("abssymbol  &probe=0x%lx (want 0x4) value=%p SysBase=%p  %s\n",
		       (unsigned long)addr, viaabs, real, ok ? "ok" : "NO");
		if (ok)
			flags |= BIT(8);
	}

	/* --- 10. the library's own four, from sysconst.S --- */
	{
		ULONG a_exec = (ULONG)&AbsExecBase;
		ULONG a_cust = (ULONG)&custom;
		ULONG a_ciaa = (ULONG)&ciaa;
		ULONG a_ciab = (ULONG)&ciab;
		void *sb     = AbsExecBase;	/* a read from location 4 */
		int ok = (a_exec == 4UL)
		      && (a_cust == 0xdff000UL)
		      && (a_ciaa == 0xbfe001UL)
		      && (a_ciab == 0xbfd000UL)
		      && (sb == (void *)SysBase);

		printf("sysconst   exec=0x%lx cust=0x%lx ciaa=0x%lx ciab=0x%lx read=%p  %s\n",
		       (unsigned long)a_exec, (unsigned long)a_cust,
		       (unsigned long)a_ciaa, (unsigned long)a_ciab, sb,
		       ok ? "ok" : "NO");
		if (ok)
			flags |= BIT(9);
	}

	printf("all blocks passed = %lu (1023 means yes)\n", (unsigned long)flags);
	return (int)(flags + 128);
}
