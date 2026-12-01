/* sigmasktest - sigprocmask(), newly written for libgloss, and the ndbm/hash
 * database it unblocks.
 *
 * WHY THIS EXISTS.  The undefined-symbol sweep found sigprocmask referenced by
 * libcwos.a(lib_a-hash_page.o) and defined by nothing under /gg, so the whole
 * ndbm database was unlinkable.  Measured: both "-u __get_page" and a real
 * dbm_open() caller failed with "undefined reference to sigprocmask", and both
 * link against a patched libglosswos.a (69920 b and 71532 b).
 *
 * WHAT sigprocmask DOES HERE, AND WHY THAT IS NOT A CHEAT.  Nothing on this
 * system delivers a signal asynchronously: signal.c:132-149 shows newlib's
 * _raise_r running the handler on the caller's own stack, and libgloss's
 * kill.c turns SIGTERM/SIGINT into SignalPPC(task, SIGBREAKF_CTRL_C), a bit
 * the task must poll.  So the mask cannot change what the machine does, and
 * the implementation is bookkeeping with no OS call at all -- measured: the
 * object needs only __errno.
 *
 * That makes blocks 1-8 a CONTRACT test, not a behaviour test: the only thing
 * that can be wrong is the bookkeeping, so each block asserts an exact mask
 * value rather than looking for an effect.
 *
 * BLOCK 9 IS THE POINT OF THE EXERCISE.  Whether the database works was NOT
 * established by anything so far -- linking is not working.  hash_page.c also
 * needs mkstemp, lseek, read, write and unlink, and HAVE_FCNTL is undefined
 * for this host (newlib audit N5), so hash_page.c:872-874 compiles its fcntl
 * out.  Block 9 does a real dbm_open/store/fetch/delete/close round trip.  If
 * it fails, that is a finding in its own right and the block says where it
 * stopped and with which errno.
 *
 * MEASURED SIGNAL NUMBERS for this target, taken from the preprocessor because
 * sys/signal.h carries five alternative blocks with conflicting values:
 * NSIG 32, SIGINT 2, SIGABRT 6, SIGKILL 9, SIGPIPE 13, SIGALRM 14, SIGTERM 15,
 * SIGSTOP 17.  sigset_t is unsigned long and the set macros shift by the
 * signal number.  Masks below are printed in hex so a wrong bit is obvious.
 *
 * FILES: block 9 writes in PROGDIR:, never RAM:, and removes what it made --
 * dbm_open appends DBM_SUFFIX ".db" (ndbm.h:63).  ndbm.h is NOT installed
 * under /gg, so this probe was built against a copy of newlib's own header;
 * that missing header is itself worth recording.
 *
 * Exit code is the bitmask + 128, per the campaign procedure: all nine = 639.
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include <signal.h>
#include <fcntl.h>
#include <ndbm.h>

static int mask = 0;

static void pass(int bit, const char *what)
{
  mask |= (1 << (bit - 1));
  printf("    PASS  %s\n", what);
}

static void fail(int bit, const char *what)
{
  (void) bit;
  printf("    FAIL  %s\n", what);
}

/* Returns the current mask by the pure-query form, which block 4 proves does
   not disturb it. */
static sigset_t query(void)
{
  sigset_t cur = 0;

  (void) sigprocmask(SIG_BLOCK, NULL, &cur);
  return cur;
}

static int expect(sigset_t got, sigset_t want, const char *what)
{
  printf("      %-28s got %08lx  want %08lx  %s\n", what,
         (unsigned long) got, (unsigned long) want,
         got == want ? "ok" : "WRONG");
  return got == want;
}

int main(void)
{
  sigset_t all;

  printf("sigmasktest - sigprocmask and the ndbm database\n");
  printf("NSIG=%d SIGKILL=%d SIGSTOP=%d SIGPIPE=%d SIGALRM=%d EINVAL=%d\n",
         NSIG, SIGKILL, SIGSTOP, SIGPIPE, SIGALRM, EINVAL);
  printf("sizeof(sigset_t)=%d\n\n", (int) sizeof(sigset_t));

  /* The cast is required, not decoration: sys/signal.h:200 defines
     sigfillset(what) as (*(what) = ~(0), 0), and discarding that comma
     expression draws -Wunused-value under -Wall -Wextra.  hash_page.c:868
     writes it the same way, (void)sigfillset(&set).  */
  (void) sigfillset(&all);

  /* ---------------------------------------------------------------- 1 ---- */
  printf("1. SIG_BLOCK accumulates, from a known starting point\n");
  {
    sigset_t z = 0, s, old;
    int rc1, rc2, ok = 1;

    rc1 = sigprocmask(SIG_SETMASK, &z, NULL);	/* start clean */
    s = (sigset_t) ((1UL << SIGALRM) | (1UL << SIGPIPE));
    rc2 = sigprocmask(SIG_BLOCK, &s, &old);
    printf("      SETMASK rc=%d  BLOCK rc=%d  old=%08lx\n",
           rc1, rc2, (unsigned long) old);
    if (rc1 != 0 || rc2 != 0) ok = 0;
    if (!expect(old, 0, "old mask before BLOCK")) ok = 0;
    if (!expect(query(), s, "after BLOCK ALRM|PIPE")) ok = 0;

    if (ok) pass(1, "SIG_BLOCK set exactly the two bits asked for");
    else    fail(1, "SIG_BLOCK did not produce the expected mask");
  }

  /* ---------------------------------------------------------------- 2 ---- */
  printf("\n2. SIG_UNBLOCK removes only what it names\n");
  {
    sigset_t s = (sigset_t) (1UL << SIGPIPE);
    int rc, ok = 1;

    rc = sigprocmask(SIG_UNBLOCK, &s, NULL);
    printf("      rc=%d\n", rc);
    if (rc != 0) ok = 0;
    if (!expect(query(), (sigset_t) (1UL << SIGALRM), "only ALRM left")) ok = 0;

    if (ok) pass(2, "SIG_UNBLOCK cleared PIPE and left ALRM");
    else    fail(2, "SIG_UNBLOCK removed the wrong bits");
  }

  /* ---------------------------------------------------------------- 3 ---- */
  printf("\n3. SIG_SETMASK replaces wholesale rather than merging\n");
  {
    sigset_t s = (sigset_t) ((1UL << SIGINT) | (1UL << SIGTERM));
    sigset_t old;
    int rc, ok = 1;

    rc = sigprocmask(SIG_SETMASK, &s, &old);
    printf("      rc=%d  old=%08lx\n", rc, (unsigned long) old);
    if (rc != 0) ok = 0;
    if (!expect(old, (sigset_t) (1UL << SIGALRM), "old mask was ALRM")) ok = 0;
    if (!expect(query(), s, "now exactly INT|TERM")) ok = 0;

    if (ok) pass(3, "SIG_SETMASK replaced the mask and reported the old one");
    else    fail(3, "SIG_SETMASK merged instead of replacing");
  }

  /* ---------------------------------------------------------------- 4 ---- */
  printf("\n4. set == NULL is a PURE QUERY: it must change nothing, and an\n");
  printf("   invalid how must NOT be an error then (POSIX: how is not\n");
  printf("   significant when set is a null pointer)\n");
  {
    sigset_t before = query();
    sigset_t got = 0;
    int rc, ok = 1;

    rc = sigprocmask(9999, NULL, &got);	/* nonsense how, NULL set */
    printf("      sigprocmask(9999, NULL, &got) rc=%d  got=%08lx\n",
           rc, (unsigned long) got);
    if (rc != 0)
      { printf("      a NULL set must not fail on how\n"); ok = 0; }
    if (!expect(got, before, "reported the current mask")) ok = 0;
    if (!expect(query(), before, "and left it unchanged")) ok = 0;

    if (ok) pass(4, "NULL set is a query and ignores how");
    else    fail(4, "NULL set was mishandled");
  }

  /* ---------------------------------------------------------------- 5 ---- */
  printf("\n5. an invalid how WITH a set: -1, errno %d, mask untouched\n", EINVAL);
  {
    sigset_t before = query();
    sigset_t s = all;
    sigset_t oset = 0x5a5a5a5aUL;
    int rc, e, ok = 1;

    errno = 4321;			/* sentinel: no call here sets 4321 */
    rc = sigprocmask(4242, &s, &oset);
    e = errno;
    printf("      rc=%d  errno=%d  oset=%08lx (must stay 5a5a5a5a)\n",
           rc, e, (unsigned long) oset);
    if (rc != -1)
      { printf("      wanted -1\n"); ok = 0; }
    if (e != EINVAL)
      { printf("      wanted errno %d, got %d\n", EINVAL, e); ok = 0; }
    if (oset != 0x5a5a5a5aUL)
      { printf("      a failing call wrote oset\n"); ok = 0; }
    if (!expect(query(), before, "mask unchanged after failure")) ok = 0;

    if (ok) pass(5, "bad how gives -1/EINVAL and changes nothing");
    else    fail(5, "bad how was mishandled");
  }

  /* ---------------------------------------------------------------- 6 ---- */
  printf("\n6. a FULL set must round-trip EXACTLY, SIGKILL (%d) and SIGSTOP\n",
         SIGKILL);
  printf("   (%d) included.  POSIX only forbids blocking signals that cannot\n",
         SIGSTOP);
  printf("   be ignored, and on this target that set is EMPTY: signal.c has\n");
  printf("   no special case for any signal, so all of them can be ignored.\n");
  {
    sigset_t s = all;
    sigset_t cur, unb;
    int rc, ok = 1;

    rc = sigprocmask(SIG_SETMASK, &s, NULL);
    cur = query();
    unb = (sigset_t) ((1UL << SIGKILL) | (1UL << SIGSTOP));
    printf("      rc=%d  sigfillset gave %08lx, mask now %08lx\n",
           rc, (unsigned long) all, (unsigned long) cur);
    if (rc != 0) ok = 0;
    if (!expect(cur, all, "full set stored verbatim")) ok = 0;
    if ((cur & unb) != unb)
      {
        printf("      KILL/STOP were dropped - that is the Unix rule, which\n");
        printf("      this port does not implement, so SIG_SETMASK(x) then\n");
        printf("      query no longer returns x\n");
        ok = 0;
      }

    if (ok) pass(6, "no bits invented or dropped on a full set");
    else    fail(6, "the mask is not stored verbatim");
  }

  /* ---------------------------------------------------------------- 7 ---- */
  printf("\n7. oset == set must work: the OLD value out, the new one applied\n");
  {
    sigset_t z = 0, both;
    int rc, ok = 1;

    (void) sigprocmask(SIG_SETMASK, &z, NULL);
    both = (sigset_t) (1UL << SIGABRT);
    rc = sigprocmask(SIG_SETMASK, &both, &both);	/* same object */
    printf("      rc=%d  both=%08lx (must be the OLD 00000000)\n",
           rc, (unsigned long) both);
    if (rc != 0) ok = 0;
    if (both != 0)
      { printf("      the old value was not captured before the write\n"); ok = 0; }
    if (!expect(query(), (sigset_t) (1UL << SIGABRT), "new mask applied")) ok = 0;

    if (ok) pass(7, "aliasing oset and set is safe");
    else    fail(7, "aliasing clobbered the old value");
  }

  /* ---------------------------------------------------------------- 8 ---- */
  printf("\n8. oset == NULL accepted, and the mask restored to empty\n");
  {
    sigset_t z = 0;
    int rc, ok = 1;

    rc = sigprocmask(SIG_SETMASK, &z, NULL);
    printf("      rc=%d\n", rc);
    if (rc != 0) ok = 0;
    if (!expect(query(), 0, "mask is empty again")) ok = 0;

    if (ok) pass(8, "NULL oset accepted, mask cleared");
    else    fail(8, "NULL oset mishandled");
  }

  /* ---------------------------------------------------------------- 9 ---- */
  printf("\n9. THE POINT: does the ndbm database actually WORK?\n");
  printf("   dbm_open appends \".db\" (ndbm.h:63); this writes in PROGDIR:\n");
  {
    DBM *db;
    datum k, v, got;
    int ok = 1;

    errno = 0;
    db = dbm_open("PROGDIR:sigdbtest", O_RDWR | O_CREAT, 0666);
    printf("      dbm_open = %08lx  errno=%d\n", (unsigned long) db, errno);

    if (db == NULL)
      {
        printf("      *** it LINKS but does not OPEN.  That is a finding:\n");
        printf("      hash_page.c also needs mkstemp/lseek/read/write/unlink,\n");
        printf("      and HAVE_FCNTL is undefined here so :872-874 is compiled\n");
        printf("      out.  sigprocmask is not implicated - blocks 1-8 passed.\n");
        fail(9, "dbm_open failed; the db needs more than sigprocmask");
      }
    else
      {
        k.dptr = (void *) "alpha";  k.dsize = 5;
        v.dptr = (void *) "0123456789";  v.dsize = 10;

        errno = 0;
        if (dbm_store(db, k, v, DBM_INSERT) != 0)
          { printf("      dbm_store failed, errno=%d\n", errno); ok = 0; }
        else
          {
            got = dbm_fetch(db, k);
            printf("      dbm_fetch dsize=%d dptr=%08lx \"%.*s\"\n",
                   got.dsize, (unsigned long) got.dptr,
                   got.dsize > 0 ? got.dsize : 0,
                   got.dptr ? (char *) got.dptr : "");
            if (got.dptr == NULL || got.dsize != 10
                || memcmp(got.dptr, "0123456789", 10) != 0)
              { printf("      what came back is not what went in\n"); ok = 0; }

            if (dbm_delete(db, k) != 0)
              { printf("      dbm_delete failed, errno=%d\n", errno); ok = 0; }
            else
              {
                got = dbm_fetch(db, k);
                if (got.dptr != NULL)
                  { printf("      still there after delete\n"); ok = 0; }
              }
          }

        dbm_close(db);
        printf("      closed; removing PROGDIR:sigdbtest.db\n");
        remove("PROGDIR:sigdbtest.db");
        remove("PROGDIR:sigdbtest.dir");
        remove("PROGDIR:sigdbtest.pag");

        if (ok) pass(9, "dbm_open/store/fetch/delete/close all worked");
        else    fail(9, "the database opened but misbehaved");
      }
  }

  {
    int i;
    printf("\nblocks passed: ");
    for (i = 1; i <= 9; i++) putchar((mask & (1 << (i - 1))) ? '1' : '0');
    printf("   mask = %d of 511\n", mask);
    printf(mask == 511 ? "ALL PASSED\n" : "SOMETHING FAILED\n");
    printf("exit code will be %d (mask + 128)\n", mask + 128);
  }
  return mask + 128;
}
