/*
 * $Id$
 *
 * Adapted for NewLib3 by Dennis van der Boon in 2019
 */

#include "config.h"
#include <_ansi.h>
#include <_syslist.h>
#include <sys/types.h>
#include <sys/stat.h>
#include <errno.h>

#pragma pack(push,2)
#include <dos/dosextens.h>
#include <proto/dos.h>
#include <proto/exec.h>
#include <powerpc/powerpc.h>
#include <powerpc/powerpc_protos.h>
#pragma pack(pop)

extern void __seterrno_from(long amigaerror);
#include "amigapath.h"
extern int __mystat(struct stat *buf, struct FileInfoBlock *fib);

/* The 68k part of stat(): FindTask(), Lock(), Examine(), UnLock() and IoErr()
   in one trip to the 68k.  Each of them was a trip of its own, of about 0.4 ms
   on a PPC 750: stat() of a file on disk took 5.5 ms there, and now 2.7 ms.

     d0 = __stat68k (a0 = name, a1 = fib, a2 = DOSBase, a6 = SysBase)

   d0 is 0 or the error of DOS, -1 if DOS gives none.  Only the parts of the
   FileInfoBlock that __mystat() reads are copied to fib.

   This is 68k code.  The section "startup" is the first hunk of a program,
   with the 68k startup at its begin.  */
extern char __stat68k[];

__asm__ (
  "	.pushsection startup,\"ax\"\n"
  "	.balign	4\n"
  "	.globl	__stat68k\n"
  "__stat68k:\n"
  "	.short	0x4e55,0xfef8                     \n"	/* linkw a5,#-264  the FileInfoBlock, and 4 to align it */
  "	.short	0x48e7,0x3c3a                     \n"	/* moveml d2-d5/a2-a4/a6,sp@- */
  "	.short	0x2808                            \n"	/* movel a0,d4 */
  "	.short	0x2649                            \n"	/* moveal a1,a3 */
  "	.short	0x93c9                            \n"	/* subal a1,a1 */
  "	.short	0x4eae,0xfeda                     \n"	/* jsr a6@(-294)  FindTask (NULL) */
  "	.short	0x2840                            \n"	/* moveal d0,a4 */
  "	.short	0x49ec,0x00b8                     \n"	/* lea a4@(184),a4  &pr_WindowPtr: no requesters */
  "	.short	0x2f14                            \n"	/* movel a4@,sp@- */
  "	.short	0x7aff                            \n"	/* moveq #-1,d5 */
  "	.short	0x2885                            \n"	/* movel d5,a4@ */
  "	.short	0x2c4a                            \n"	/* moveal a2,a6 */
  "	.short	0x2204                            \n"	/* movel d4,d1 */
  "	.short	0x74fe                            \n"	/* moveq #-2,d2 */
  "	.short	0x4eae,0xffac                     \n"	/* jsr a6@(-84)  Lock (name, SHARED_LOCK) */
  "	.short	0x2800                            \n"	/* movel d0,d4 */
  "	.short	0x674c                            \n"	/* beqs 78 */
  "	.short	0x2204                            \n"	/* movel d4,d1 */
  "	.short	0x45ed,0xfefb                     \n"	/* lea a5@(-261),a2 */
  "	.short	0x240a                            \n"	/* movel a2,d2 */
  "	.short	0x0242,0xfffc                     \n"	/* andiw #-4,d2 */
  "	.short	0x2442                            \n"	/* moveal d2,a2 */
  "	.short	0x4eae,0xff9a                     \n"	/* jsr a6@(-102)  Examine (lock, fib) */
  "	.short	0x4a80                            \n"	/* tstl d0 */
  "	.short	0x6724                            \n"	/* beqs 66 */
  "	.short	0x7a00                            \n"	/* moveq #0,d5 */
  "	.short	0x2692                            \n"	/* movel a2@,a3@ */
  "	.short	0x276a,0x0004,0x0004              \n"	/* movel a2@(4),a3@(4) */
  "	.short	0x276a,0x0074,0x0074              \n"	/* movel a2@(116),a3@(116) */
  "	.short	0x4cea,0x010f,0x007c              \n"	/* moveml a2@(124),d0-d3/a0 */
  "	.short	0x48eb,0x010f,0x007c              \n"	/* moveml d0-d3/a0,a3@(124) */
  "	.short	0x276a,0x00e0,0x00e0              \n"	/* movel a2@(224),a3@(224) */
  "	.short	0x600a                            \n"	/* bras 70 */
  "	.short	0x4eae,0xff7c                     \n"	/* jsr a6@(-132)  IoErr () */
  "	.short	0x4a80                            \n"	/* tstl d0 */
  "	.short	0x6702                            \n"	/* beqs 70 */
  "	.short	0x2a00                            \n"	/* movel d0,d5 */
  "	.short	0x2204                            \n"	/* movel d4,d1 */
  "	.short	0x4eae,0xffa6                     \n"	/* jsr a6@(-90)  UnLock (lock) */
  "	.short	0x600a                            \n"	/* bras 82 */
  "	.short	0x4eae,0xff7c                     \n"	/* jsr a6@(-132)  IoErr () */
  "	.short	0x4a80                            \n"	/* tstl d0 */
  "	.short	0x6702                            \n"	/* beqs 82 */
  "	.short	0x2a00                            \n"	/* movel d0,d5 */
  "	.short	0x289f                            \n"	/* movel sp@+,a4@ */
  "	.short	0x2005                            \n"	/* movel d5,d0 */
  "	.short	0x4cdf,0x5c3c                     \n"	/* moveml sp@+,d2-d5/a2-a4/a6 */
  "	.short	0x4e5d                            \n"	/* unlk a5 */
  "	.short	0x4e75                            \n"	/* rts */
  "	.short	0x4e71                            \n"	/* nop */
  "	.popsection\n"
);

int _stat (const char *file, struct stat *st)
{
  struct FileInfoBlock fib;  /* only what __mystat() reads is filled in */
  struct PPCArgs args;

  if((file=__amigapath(file))==NULL)
    return -1;

  args.PP_Code = (APTR)__stat68k;
  args.PP_Offset = 0;
  args.PP_Flags = 0;
  args.PP_Stack = NULL;
  args.PP_StackSize = 0;
  args.PP_Regs[PPREG_A0] = (ULONG)file;
  args.PP_Regs[PPREG_A1] = (ULONG)&fib;
  args.PP_Regs[PPREG_A2] = (ULONG)DOSBase;
  args.PP_Regs[PPREG_A6] = (ULONG)SysBase;
  Run68K(&args);

  if(args.PP_Regs[PPREG_D0]!=0)
  {
    __seterrno_from(args.PP_Regs[PPREG_D0]);
    return -1;
  }
  return __mystat(st,&fib);
}
