/*
 * getentropy.c -- a seed source for newlib's arc4random on WarpOS.
 *
 * Written 2 Dec 2026.  Rewritten 3 Dec 2026 on the E-clock source, after
 * five hardware runs measured every alternative.
 *
 * ---------------------------------------------------------------------
 * WHY THIS SOURCE: HIS MEASUREMENTS, 3 Dec 2026, on powerpc.library 17.17
 * ---------------------------------------------------------------------
 * Timebase measured at 24749393 Hz against the E-clock, not the 25000000
 * that pp_BusClock >> 2 implies -- pp_BusClock is a per-device constant
 * (setupppc.c:977,1029 and constants.h:66-69), and FIXES-STATUS.md:284
 * already recorded that "a card with another DDR clock needs a measured
 * clock".
 *
 *   source                              min-entropy  lags 1..16     cost
 *   mftb low byte at ReadEClock return   5.64 bits   all |r|<=0.13  405 us
 *   ReadEClock crossing cost             4.06 bits   all <=0.047    same
 *   mftb after Delay(1)                  5.06 bits   clean          33 ms
 *   DEC low byte, 256/256 values         7.51 bits   0.87 at lag 8  1.31 us
 *   mftb after WaitTime(0,1000)          6.06 bits   0.887 at lag 5 1006 us
 *   ITER spin, SPIN_TICKS 512            0.323 bits  clean          20.5 us
 *   ITER spin, SPIN_TICKS 32             0.739 bits  0.393 at lag 5 1.28 us
 *   GETINFO_CPULOAD / SYSTEMLOAD         4 values    0.95 decaying  --
 *
 * The two spin sources are GONE.  The earlier version used SPIN_TICKS 32,
 * and the lag sweep found **+0.393 at lags 5, 10 and 15** -- a period-5
 * component, invisible to the lags 1..3 measured before it.  DEC has the
 * best distribution of all but is periodic at lags 8 and 16; why is not
 * established, so it is not used here.
 *
 * Only the two E-clock quantities were clean at every lag to 16, and both
 * come from one ReadEClock call, so both are harvested per crossing:
 *   - the CROSSING COST (t1 - t0), which is the timing variation itself
 *   - the TIMEBASE VALUE at return (t1), and the E-clock counter (ev_lo)
 *
 * Call costs measured the same run: a Run68K crossing is 365.7 us
 * (FindTask, least 68k-side work); ReadEClock 405.3 us; AvailMem MEMF_ANY
 * 379.7 and MEMF_LARGEST 456.8; AllocVecPPC+FreeVecPPC 750.6 us, dearer
 * than a crossing; mftb 0.002 us; FindTaskPPC 0.081; GetInfo 0.223.
 *
 * SIZING IS DELIBERATELY CONSERVATIVE.  BITS_PER_CROSSING is 4, the LOWER
 * of the two measured figures, so a 40-byte request takes 80 crossings and
 * about 32 ms at this card's 405 us.  He notes Run68K ranges 366-600 us
 * across PPC card types, which scales the cost (80 x 600 us = 48 ms); the
 * entropy on other cards is UNMEASURED, which is why the conservative
 * figure and both harvests are used rather than the 5.64-bit one alone.
 *
 * ---------------------------------------------------------------------
 * CONTEXT AND FAILURE
 * ---------------------------------------------------------------------
 * Ordinary PPC task context.  newlib calls this from _rs_stir()
 * (arc4random.c:89) the first time a program touches arc4random().  It
 * opens timer.device, which allocates; it takes no locks and prints
 * nothing.
 *
 * IF timer.device WILL NOT OPEN this falls back to the cheap sources and
 * still returns 0.  That is a judgement, not a measurement, and it is
 * recorded here so it can be changed: arc4random.c:89-90 calls
 * _getentropy_fail() when getentropy returns -1, arc4random.h:69 makes
 * that raise(SIGKILL), and libgloss's kill.c:20 handles only SIGTERM and
 * SIGINT -- returning EINVAL for anything else.  So the raise RETURNS, the
 * program survives, and _rs_init() at arc4random.c:93 would key ChaCha
 * from an UNINITIALISED stack buffer.  A weaker seed is better than that.
 * The fallback's entropy is NOT quantified.
 */

/* A LIBRARY OBJECT MUST NOT DEFINE TimerBase.  An earlier draft did, and
   the link against a program that also opens timer.device failed with
   "multiple definition of `TimerBase'" -- which is what any such program
   would have hit.  proto/timer.h:12 guards its extern declaration with
   __NOLIBBASE__, and powerup/ppcinline/timer.h:10-12 takes the base's name
   from TIMER_BASE_NAME, so both are redirected here and the base lives as
   a LOCAL in getentropy() -- no global, no static, nothing to clash.
   __NOLIBBASE__ is NOT used: it is global, so it also suppressed SysBase's
   declaration in proto/exec.h and every exec call failed to compile.
   Redirecting the name is enough -- proto/timer.h's extern TimerBase is
   then just an unused declaration, which defines no symbol.  */
#define TIMER_BASE_NAME ge_TimerBase

#pragma pack(push,2)
#include <exec/types.h>
#include <exec/memory.h>
#include <exec/io.h>
#include <utility/tagitem.h>
#include <devices/timer.h>
#include <powerpc/powerpc.h>
#include <proto/exec.h>
#include <proto/timer.h>
#include <powerpc/powerpc_protos.h>
#pragma pack(pop)

#include "config.h"
#include <_ansi.h>
#include <unistd.h>
#include <errno.h>

/* POSIX: getentropy() fails above 256 bytes.  newlib's _rs_stir() asks for
   KEYSZ + IVSZ == 40 (arc4random.c:46-47,87).  */
#define GETENTROPY_MAX 256

/* The LOWER of the two measured figures, 4.06 bits for the crossing cost,
   rounded down.  320 bits therefore takes 80 crossings.  */
#define BITS_PER_CROSSING 4

static ULONG
tb_lo (void)
{
  ULONG t;
  __asm__ volatile ("mftb %0" : "=r" (t));
  return t;
}

static ULONG
tb_hi (void)
{
  ULONG t;
  __asm__ volatile ("mftbu %0" : "=r" (t));
  return t;
}

/* Murmur3 fmix32: diffuses the collected bits.  Not a cryptographic hash
   and not used as one.  */
static ULONG
mix32 (ULONG h)
{
  h ^= h >> 16;
  h *= 0x85ebca6bUL;
  h ^= h >> 13;
  h *= 0xc2b2ae35UL;
  h ^= h >> 16;
  return h;
}

static ULONG carry = 0x9e3779b9UL;
static ULONG calls = 0;

int
getentropy (void *buf, size_t buflen)
{
  unsigned char *out = (unsigned char *) buf;
  volatile ULONG marker;
  /* the device base the ReadEClock macro expands against, local on
     purpose -- see the TIMER_BASE_NAME note at the top */
  struct Library *ge_TimerBase = NULL;
  struct MsgPort *port = NULL;
  struct timerequest *tr = NULL;
  struct EClockVal ev;
  struct TagItem tags[3];
  ULONG acc, hi, lo, hi2, t0, t1, word;
  ULONG need, taken, nwords, per;
  size_t done;
  int opened = 0;

  if (buflen > GETENTROPY_MAX)
    {
      errno = EIO;
      return -1;
    }
  if (buf == NULL)
    {
      errno = EFAULT;
      return -1;
    }
  if (buflen == 0)
    return 0;

  /* ---- per-call state, all PPC-native ---------------------------- */
  do
    {
      hi = tb_hi ();
      lo = tb_lo ();
      hi2 = tb_hi ();
    }
  while (hi != hi2);                 /* functionsppc.c:2926-2934's shape */

  marker = 0;
  acc = carry;
  acc ^= mix32 (lo);
  acc ^= mix32 (hi);
  acc ^= mix32 ((ULONG) (APTR) &marker);
  acc ^= mix32 ((ULONG) FindTaskPPC (NULL));      /* native, LVO -346 */
  acc ^= mix32 (++calls);

  tags[0].ti_Tag = GETINFO_CPULOAD;    tags[0].ti_Data = 0;
  tags[1].ti_Tag = GETINFO_SYSTEMLOAD; tags[1].ti_Data = 0;
  tags[2].ti_Tag = TAG_DONE;           tags[2].ti_Data = 0;
  GetInfo (tags);                                  /* native, LVO -592 */
  acc ^= mix32 ((ULONG) tags[0].ti_Data);
  acc ^= mix32 ((ULONG) tags[1].ti_Data);

  /* ---- open timer.device for the E-clock -------------------------- */
  /* the pattern from his own tests/radeontime.c:294-296 */
  if ((port = CreateMsgPort ()))
    {
      if ((tr = (struct timerequest *)
             CreateIORequest (port, sizeof (struct timerequest))))
        {
          if (!OpenDevice ((STRPTR) TIMERNAME, UNIT_ECLOCK,
                           (struct IORequest *) tr, 0))
            {
              ge_TimerBase = (struct Library *) tr->tr_node.io_Device;
              opened = 1;
            }
        }
    }

  /* ---- harvest ---------------------------------------------------- */
  /* Crossings needed for the whole request, at the conservative rate.  */
  need = ((ULONG) buflen * 8 + BITS_PER_CROSSING - 1) / BITS_PER_CROSSING;
  taken = 0;

  /* crossings per output word, over the real word count: a 40-byte
     request is 10 words and 80 crossings, so 8 each.  */
  nwords = ((ULONG) buflen + sizeof (ULONG) - 1) / sizeof (ULONG);
  per = (need + nwords - 1) / nwords;
  if (per == 0)
    per = 1;

  for (done = 0; done < buflen; )
    {
      size_t n, i;

      if (opened)
        {
          ULONG s;
          for (s = 0; s < per && taken < need; s++, taken++)
            {
              t0 = tb_lo ();
              ReadEClock (&ev);
              t1 = tb_lo ();
              acc ^= mix32 (t1 - t0);        /* the crossing cost: 4.06 bits */
              acc ^= mix32 (t1);             /* tb at return:      5.64 bits */
              acc ^= mix32 (ev.ev_lo);       /* the E-clock counter          */
              acc ^= mix32 (ev.ev_hi);
            }
        }
      else
        {
          /* No device: the cheap sources only.  Entropy NOT quantified.  */
          ULONG s;
          for (s = 0; s < per; s++)
            {
              acc ^= mix32 (tb_lo ());
              acc ^= mix32 ((ULONG) FindTaskPPC (NULL));
            }
        }

      word = mix32 (acc);

      n = buflen - done;
      if (n > sizeof (ULONG))
        n = sizeof (ULONG);
      for (i = 0; i < n; i++)
        out[done + i] = (unsigned char) (word >> (8 * i));
      done += n;
    }

  /* ---- close down ------------------------------------------------- */
  if (opened)
    {
      CloseDevice ((struct IORequest *) tr);
      ge_TimerBase = NULL;
    }
  if (tr)
    DeleteIORequest ((struct IORequest *) tr);
  if (port)
    DeleteMsgPort (port);

  carry = acc;
  return 0;
}
