/*
 * $Id$
 *
 * Remake attempt of the startup file for WOS as the source
 * of the original was lost. By Dennis van der Boon in 2020.
 */


//****************************************************************************

#pragma pack(push,2)
#include <exec/types.h>
#include <powerpc/powerpc.h>
#include <proto/exec.h>
#include <powerpc/tasksPPC.h>
#include <exec/tasks.h>

//****************************************************************************

ULONG __SaveLR, __SaveSP, _WBenchMsg, __commandlen, __commandline; 
LONG __argc, __Saveerror;
char **__argv;

struct DosLibrary* DOSBase = NULL;
struct ExecBase* SysBase = NULL;
struct Library* PowerPCBase = NULL;

//****************************************************************************

struct CallFunction {
APTR cf_Function;
LONG cf_Priority;
};

struct TaskObject {
  struct Node n;                /* contains task name and priority */
  UBYTE flags;
  UBYTE id;                     /* used to check a TaskObject pointer */
  ULONG reserved1[6];
  struct Task *m68kParent;      /* parent 68k process, for sync. tasks */
  APTR start_addr;              /* ptr to the task's first instruction */
  ULONG stacksize;
  ULONG args[8];                /* r3 - r10 */
  struct Library *PPCBase;      /* our library base */
  BPTR inputhandle;             /* the standard I/O handles */
  BPTR outputhandle;
  BPTR errorhandle;
  BPTR progdirLock;             /* PROGDIR: lock from parent */
  BPTR curdirLock;              /* current directory lock from parent */
  ULONG reserved2;
  void *msg_data;               /* only relevant, if we really have a */
  ULONG msg_length;             /*  startup msg (PPCTASKTAG_STARTUP_MSG) */
  ULONG msg_id;
  char reserved3[32];
/* PPC-only data below */
  struct TaskPPC *this;
  APTR initialstack;            /* ptr to task's initial V.4 stack frame */
  APTR exit_addr;               /* function to call on PPCFinishTask() */
  ULONG reserved4;
  ULONG Ext_UserData;
  char reserved5[32];
};

#define TskObj_idMagic 0xa5

#pragma pack(pop)

//****************************************************************************

void  _exit(LONG rval);
void __start (char* commandline, struct PPCBase* PowerPCBase, ULONG wbenchmsg, ULONG commandlen, struct TaskObject* taskobj,
	      ULONG savedlr, ULONG savedsp);
void callfuncs(APTR list, ULONG flag);

extern APTR __initlist, __exitlist, __ctrslist, __dtrslist;
extern LONG main(LONG, char**);

/* The frame table for C++ exceptions.  The linker script marks its start
   and writes the zero length word that ends the scan.  Nothing else in a
   WarpOS link registers it: the warpup spec supplies only startupwos.o and
   end.o, no crtbegin/crtend.  BOTH symbols are weak, so this object links
   anywhere: with a linker script that does not define __EH_FRAME_BEGIN__
   (the installed ppc-morphos-ld) it resolves to 0 and the call is skipped,
   and in a C program that never drags the unwinder in
   __register_frame_info is 0 for the same reason.  Those two sit in the
   same libgcc member as _Unwind_Find_FDE, so the registry is present
   whenever unwinding is.  */
extern const char __EH_FRAME_BEGIN__[] __attribute__((weak));
extern void __register_frame_info (const void*, void*) __attribute__((weak));
static ULONG __eh_frame_object[6];	/* sizeof (struct object) == 24 */

//****************************************************************************

	__asm(".section .init\n"
	".globl __initlist\n"
	".type __initlist,@function\n"
	"__initlist:\n"
	".section .fini\n"
	".globl __exitlist\n"
	".type __exitlist,@function\n"
	"__exitlist:\n"
	".section .ctors\n"
	".globl __ctrslist\n"
	"__ctrslist:\n"
	".section .dtors\n"
	".globl __dtrslist\n"
	"__dtrslist:\n"
	".globl _start\n"		/* the real entry: fills r7..r9 */
	".globl __start\n"
	".globl _exit\n"
	".globl __nocommandline\n"
	".section .text\n"
	);

//****************************************************************************

	/* No absolute addressing here: the SP/LR save moved into __start.
	   mr 7,2 still supplies __start's fifth argument (taskobj), which the
	   68k stub does not pass.  */
	__asm("_start:\tnop\n\t"
	"mflr 8\n\t"		/* the 68k caller's return address -> arg 6 */
	"mr 9,1\n\t"		/* its stack pointer          -> arg 7 */
	"mr 7,2\n\t"
	"b __start\n\t"
	".string \"  Compiled using ppc-warpos-gcc - Startup version 1.1  \""
	);

//****************************************************************************

void _exit(LONG rval)
{
	__Saveerror = rval;
	
	ULONG* funcpointer = (ULONG*)&__dtrslist;	
	while (funcpointer[0])
	{
		void (*dtorfunc)(void) = (APTR)funcpointer[0];
		dtorfunc();
		funcpointer++;
	}

	callfuncs((APTR)&__exitlist, 0);
	
	/* Read the three globals in C so gcc addresses them relocatably, and
	   keep only register moves in asm.  r1 is loaded last, since changing
	   the stack pointer before the other values are in registers would
	   lose them.  */
	{
		LONG  rv = __Saveerror;
		ULONG sp = __SaveSP;
		ULONG lr = __SaveLR;
		__asm volatile ("mr 3,%1\n\t"
				"mtlr %0\n\t"
				"mr 1,%2\n\t"
				"blr"
				:: "r" (lr), "r" (rv), "r" (sp));
	}
}

//****************************************************************************

void callfuncs(APTR list, ULONG flag)
{
	struct CallFunction* cf;
	ULONG nextHigh, pri;
		
	ULONG highPri = -1;
	
	while(1)
	{
		cf = (struct CallFunction*)list;
		nextHigh = 0;
		while (cf->cf_Function)
		{
			pri = (cf->cf_Priority + 1) ^ flag;
		
			if (highPri == pri)
			{
				void (*func)(void) = (APTR)cf->cf_Function;
				func();
			}
			else if ((pri < highPri) && (pri > nextHigh))
			{
				nextHigh = pri;
			}
			cf++;
		}
		if (!(nextHigh))
		{
			break;
		}
		highPri = nextHigh;
	}				
	return;
}

//**************************************************************************** 

void  __start (char* commandline, struct PPCBase* myPowerPCBase, ULONG wbenchmsg, ULONG commandlen, struct TaskObject* taskobj,
	       ULONG savedlr, ULONG savedsp)
{

	/* _start captured these in r8/r9 before any prologue ran and passes
	   them as arguments 6 and 7.  Reading them here with mflr/mr would be
	   wrong: -mrelocatable's prologue emits bcl/mflr for its GOT setup,
	   which overwrites LR, and stwu has already moved r1.  Storing plain
	   C variables keeps the accesses relocatable.  */
	__SaveLR = savedlr;
	__SaveSP = savedsp;
	
	if (myPowerPCBase->PPC_LibNode.lib_Version != 18)
	{ 
	        if ((taskobj) && (taskobj->id == TskObj_idMagic))
	        {
		        if (!(taskobj->args[0]))
		        {
			        wbenchmsg = taskobj->args[1];
		        }
		        else
		        {
			        wbenchmsg = 0;
			        while (commandline[0])
			        {
				        if ((commandline[0] == '"') && (commandline[1] == ' '))
				        {
					        commandline += 2;
					        break;
				        }
				        commandline++;
			        }

			        commandlen = 1;
			
			        char* endline = commandline;
			
			        while (endline[0])
			        {
				        commandlen++;
				        endline++;
			        }
			        endline[0] = '\n';
			        endline[1] = 0;  //buffer overflow?			
		        }
		        myPowerPCBase = (struct PPCBase*)taskobj->this->tp_PowerPCBase;
	        }
	}

	PowerPCBase = (struct Library*)myPowerPCBase;			
	SysBase = (struct ExecBase*)myPowerPCBase->PPC_SysLib;
	DOSBase = (struct DosLibrary*)myPowerPCBase->PPC_DosLib;

	__commandlen = commandlen;
	__commandline = (ULONG)commandline;
	_WBenchMsg = wbenchmsg;
 
	callfuncs((APTR)&__initlist, -1);
	
	if (__register_frame_info && __EH_FRAME_BEGIN__)
		__register_frame_info (__EH_FRAME_BEGIN__, __eh_frame_object);

	ULONG* funcpointer = (ULONG*)&__ctrslist;	
	while (funcpointer[0])
	{
		void (*ctorfunc)(void) = (APTR)funcpointer[0];
		ctorfunc();
		funcpointer++;
	}
			
	_exit(main(__argc, __argv));
}

//****************************************************************************
