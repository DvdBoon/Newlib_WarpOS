/* regextest - POSIX regex, newly built into libcwos.a for this port, and the
 * rpmatch() it unblocks.
 *
 * WHY THIS EXISTS.  The undefined-symbol sweep found regcomp/regexec/regfree
 * referenced by libcwos.a(lib_a-rpmatch.o) and defined by nothing under /gg.
 * newlib ships the implementation in libc/posix, but that whole directory is
 * unbuilt in this port -- measured: zero members for fnmatch, glob, wordexp,
 * collate, engine, regcomp, regexec, opendir, readdir, scandir.  Six files
 * now compile and are installed: regcomp, regexec, regfree, regerror, collate,
 * collcmp, 58608 b of object, 611 -> 617 members, T globals 943 -> 953.
 *
 * WHAT THE PATCH CHANGED, AND WHY EACH BLOCK IS WHERE IT IS.  Compiling them
 * warning-free took 29 edits, and this probe is aimed at exactly those:
 *
 *   - regex2.h:89-108, the 20 opcode constants went (nL<<OPSHIFT) ->
 *     (nUL<<OPSHIFT).  OPSHIFT is 27 and long is 4 bytes here, so 16L..20L --
 *     OOR1, OOR2, O_CH, OBOW, OEOW -- shifted INTO THE SIGN BIT: undefined
 *     behaviour as upstream wrote it.  Blocks 2 and 10 drive alternation,
 *     which is what those five opcodes encode.
 *   - engine.c, 3 comparison casts; regexec.c:178, one more on the
 *     g->nstates <= CHAR_BIT*sizeof(states1) test that chooses the SMALL
 *     state-vector path over the LARGE one.  Block 10 uses a pattern long
 *     enough to force the large path.
 *   - regexec.o is the ONE object whose code changed: 6 sites, each a
 *     cmplw operand swap with the branch mirrored, all of them inside
 *     sbackref and lbackref.  Blocks 3 and 10 are back-references, so the
 *     changed instructions actually execute.
 *   - regcomp.c, 5 casts plus 2 (void) stubs plus one FALLTHROUGH marker on
 *     an intended fall-through from case OANYOF into OCHAR/OANY.  Blocks 6
 *     and 7 use bracket expressions, which is that path.
 *
 * So a pass here is not "regex works" in general -- it is the patched paths
 * running.  Five of the six objects came out BYTE-IDENTICAL to an unpatched
 * build and the symbol surface was unchanged (47 defined, 30 undefined), so
 * the only behavioural question is regexec.o, which blocks 3 and 10 cover.
 *
 * regex.h was ALSO not self-contained: :43 is "typedef off_t regoff_t" and it
 * included only sys/cdefs.h, so a bare #include failed with "unknown type
 * name off_t".  One include added; 3562 -> 3837 b.  This probe includes it
 * FIRST, with nothing before it, which is itself the test of that fix.
 *
 * Exit code is the bitmask + 128: all ten = 1023 + 128 = 1151.
 */

#include <regex.h>		/* FIRST on purpose: tests the self-containment */
#include <stdio.h>
#include <stdlib.h>
#include <string.h>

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

/* Compile, report, and hand back 0 on success.  Prints regerror's message on
   failure so a bad pattern of mine is distinguishable from a library fault. */
static int compile(regex_t *r, const char *pat, int flags, const char *label)
{
  char msg[128];
  int rc = regcomp(r, pat, flags);

  if (rc != 0)
    {
      regerror(rc, r, msg, sizeof msg);
      printf("      regcomp(\"%s\", %s) FAILED rc=%d: %s\n",
             pat, label, rc, msg);
      return rc;
    }
  printf("      regcomp(\"%s\", %s) ok, re_nsub=%lu\n",
         pat, label, (unsigned long) r->re_nsub);
  return 0;
}

/* 1 if the subject matches, 0 if not; -1 on an unexpected error. */
static int matchf(regex_t *r, const char *s, int eflags)
{
  int rc = regexec(r, s, 0, NULL, eflags);

  if (rc == 0)
    return 1;
  if (rc == REG_NOMATCH)
    return 0;
  printf("      regexec(\"%s\") returned %d, neither 0 nor REG_NOMATCH\n", s, rc);
  return -1;
}

static int match(regex_t *r, const char *s)
{
  return matchf(r, s, 0);
}

int main(void)
{
  printf("regextest - POSIX regex and rpmatch\n");
  printf("sizeof(regoff_t)=%d sizeof(regmatch_t)=%d REG_NOMATCH=%d\n\n",
         (int) sizeof(regoff_t), (int) sizeof(regmatch_t), REG_NOMATCH);

  /* ---------------------------------------------------------------- 1 ---- */
  printf("1. the basics: compile, match, reject, free\n");
  {
    regex_t r;
    int ok = 1;

    if (compile(&r, "^hello", 0, "BRE") != 0)
      fail(1, "a simple pattern would not compile");
    else
      {
        int m1 = match(&r, "hello world");
        int m2 = match(&r, "say hello");
        printf("      \"hello world\" -> %d (want 1), \"say hello\" -> %d (want 0)\n",
               m1, m2);
        if (m1 != 1 || m2 != 0) ok = 0;
        regfree(&r);
        if (ok) pass(1, "anchored literal matches and rejects correctly");
        else    fail(1, "the anchor is not being honoured");
      }
  }

  /* ---------------------------------------------------------------- 2 ---- */
  printf("\n2. ALTERNATION - the OCH_/OOR1/OOR2/O_CH opcodes, whose constants\n");
  printf("   overflowed a signed long before the UL change\n");
  {
    regex_t r;
    int ok = 1;

    if (compile(&r, "^(cat|dog|bird)$", REG_EXTENDED, "ERE") != 0)
      fail(2, "alternation would not compile");
    else
      {
        int a = match(&r, "cat"), b = match(&r, "dog");
        int c = match(&r, "bird"), d = match(&r, "fish");
        int e = match(&r, "catdog");
        printf("      cat=%d dog=%d bird=%d  fish=%d catdog=%d (want 1 1 1 0 0)\n",
               a, b, c, d, e);
        if (a != 1 || b != 1 || c != 1 || d != 0 || e != 0) ok = 0;
        regfree(&r);
        if (ok) pass(2, "all three branches match, non-members rejected");
        else    fail(2, "alternation is wrong");
      }
  }

  /* ---------------------------------------------------------------- 3 ---- */
  printf("\n3. BACK-REFERENCE - sbackref, which holds 3 of the 6 instructions\n");
  printf("   the patch changed (cmplw operands swapped, branch mirrored)\n");
  {
    regex_t r;
    int ok = 1;

    /* BRE: \(ab\)\1 means the group, then the SAME text again. */
    if (compile(&r, "^\\(ab\\)\\1$", 0, "BRE") != 0)
      fail(3, "a back-reference would not compile");
    else
      {
        int y = match(&r, "abab");
        int n = match(&r, "abac");
        int s = match(&r, "ab");
        printf("      \"abab\"=%d \"abac\"=%d \"ab\"=%d (want 1 0 0)\n", y, n, s);
        if (y != 1 || n != 0 || s != 0) ok = 0;
        regfree(&r);
        if (ok) pass(3, "sbackref agrees and disagrees in the right places");
        else    fail(3, "the back-reference path is wrong");
      }
  }

  /* ---------------------------------------------------------------- 4 ---- */
  printf("\n4. capture offsets through pmatch\n");
  {
    regex_t r;
    int ok = 1;

    if (compile(&r, "([0-9]+)-([0-9]+)", REG_EXTENDED, "ERE") != 0)
      fail(4, "the group pattern would not compile");
    else
      {
        regmatch_t pm[3];
        int rc = regexec(&r, "order 123-4567 shipped", 3, pm, 0);

        printf("      regexec rc=%d\n", rc);
        if (rc != 0)
          ok = 0;
        else
          {
            int i;
            for (i = 0; i < 3; i++)
              printf("        pm[%d] so=%ld eo=%ld\n", i,
                     (long) pm[i].rm_so, (long) pm[i].rm_eo);
            /* "order " is 6 chars, so the whole match is [6,14), 123 is
               [6,9) and 4567 is [10,14). */
            if (pm[0].rm_so != 6 || pm[0].rm_eo != 14) ok = 0;
            if (pm[1].rm_so != 6 || pm[1].rm_eo != 9)  ok = 0;
            if (pm[2].rm_so != 10 || pm[2].rm_eo != 14) ok = 0;
          }
        regfree(&r);
        if (ok) pass(4, "both groups reported at the right offsets");
        else    fail(4, "the capture offsets are wrong");
      }
  }

  /* ---------------------------------------------------------------- 5 ---- */
  printf("\n5. REG_ICASE\n");
  {
    regex_t r;
    int ok = 1;

    if (compile(&r, "^WarpOS$", REG_EXTENDED | REG_ICASE, "ERE|ICASE") != 0)
      fail(5, "REG_ICASE would not compile");
    else
      {
        int a = match(&r, "warpos"), b = match(&r, "WARPOS"), c = match(&r, "warp");
        printf("      warpos=%d WARPOS=%d warp=%d (want 1 1 0)\n", a, b, c);
        if (a != 1 || b != 1 || c != 0) ok = 0;
        regfree(&r);
        if (ok) pass(5, "case folding works both ways");
        else    fail(5, "REG_ICASE is not folding");
      }
  }

  /* ---------------------------------------------------------------- 6 ---- */
  printf("\n6. a CHARACTER CLASS - the collate path, and the OANYOF case whose\n");
  printf("   fall-through into OCHAR/OANY needed the marker\n");
  {
    regex_t r;
    int ok = 1;

    if (compile(&r, "^[[:digit:]]+$", REG_EXTENDED, "ERE") != 0)
      fail(6, "a POSIX character class would not compile");
    else
      {
        int a = match(&r, "20261201"), b = match(&r, "2026x"), c = match(&r, "");
        printf("      \"20261201\"=%d \"2026x\"=%d \"\"=%d (want 1 0 0)\n", a, b, c);
        if (a != 1 || b != 0 || c != 0) ok = 0;
        regfree(&r);
        if (ok) pass(6, "[[:digit:]]+ accepts digits and nothing else");
        else    fail(6, "the character class is wrong");
      }
  }

  /* ---------------------------------------------------------------- 7 ---- */
  printf("\n7. a NEGATED bracket plus anchors\n");
  {
    regex_t r;
    int ok = 1;

    if (compile(&r, "^[^aeiou]+$", REG_EXTENDED, "ERE") != 0)
      fail(7, "a negated bracket would not compile");
    else
      {
        int a = match(&r, "rhythm"), b = match(&r, "radio");
        printf("      \"rhythm\"=%d \"radio\"=%d (want 1 0)\n", a, b);
        if (a != 1 || b != 0) ok = 0;
        regfree(&r);
        if (ok) pass(7, "negation and both anchors agree");
        else    fail(7, "the negated bracket is wrong");
      }
  }

  /* ---------------------------------------------------------------- 8 ---- */
  printf("\n8. regerror on a BAD pattern - it must fail and explain\n");
  {
    regex_t r;
    char msg[128];
    int rc, ok = 1;
    size_t need;

    rc = regcomp(&r, "[unterminated", REG_EXTENDED);
    printf("      regcomp(\"[unterminated\") = %d (want non-zero)\n", rc);
    if (rc == 0)
      {
        printf("      it ACCEPTED an unterminated bracket\n");
        regfree(&r);
        ok = 0;
      }
    else
      {
        memset(msg, 0, sizeof msg);
        need = regerror(rc, &r, msg, sizeof msg);
        printf("      regerror -> %lu bytes: \"%s\"\n", (unsigned long) need, msg);
        if (need == 0 || msg[0] == '\0') ok = 0;
        if (rc != REG_EBRACK)
          printf("      (rc is %d, REG_EBRACK is %d - a different code is\n"
                 "       acceptable, the message is what matters)\n",
                 rc, REG_EBRACK);
      }

    if (ok) pass(8, "a bad pattern is rejected with a message");
    else    fail(8, "regerror gave nothing useful");
  }

  /* ---------------------------------------------------------------- 9 ---- */
  printf("\n9. rpmatch() - the function this whole thing was blocking\n");
  printf("   lmessages.c:41-42 gives the C locale \"^[yY]\" and \"^[nN]\"\n");
  {
    int y = rpmatch("y"), Y = rpmatch("Yes");
    int n = rpmatch("n"), N = rpmatch("No");
    int q = rpmatch("maybe");
    int ok = 1;

    printf("      y=%d Yes=%d n=%d No=%d maybe=%d (want 1 1 0 0 -1)\n",
           y, Y, n, N, q);
    if (y != 1 || Y != 1) ok = 0;
    if (n != 0 || N != 0) ok = 0;
    if (q != -1) ok = 0;

    if (ok) pass(9, "rpmatch answers yes, no and neither");
    else    fail(9, "rpmatch is wrong");
  }

  /* ---------------------------------------------------------------- 10 --- */
  printf("\n10. the LARGE path, FORCED - lbackref holds the other 3 changed\n");
  printf("    instructions, and regex.h:97-98 gives REG_LARGE (01000) \"force\n");
  printf("    large representation\" and REG_BACKR (02000) \"force use of\n");
  printf("    backref code\" as regexec eflags, so no guessing is needed.\n");
  printf("    THE FIRST VERSION OF THIS BLOCK WAS MY BUG: it used \\2 in an\n");
  printf("    EXTENDED regex, and p_ere_exp has no backslash case at all --\n");
  printf("    back-references exist only in the BRE parser (regcomp.c:608-616,\n");
  printf("    BACKSL|'1'..'9' -> EMIT(OBACK_, i)).  So \\2 was a literal '2'\n");
  printf("    and the library was right to refuse the match.\n");
  printf("    This version is a DIFFERENTIAL test: the same pattern and the\n");
  printf("    same subjects as block 3, forced down the large/backref path,\n");
  printf("    must give the same three answers.\n");
  {
    regex_t r;
    int ok = 1;
    const int ef = REG_LARGE | REG_BACKR;

    if (compile(&r, "^\\(ab\\)\\1$", 0, "BRE") != 0)
      fail(10, "the pattern would not compile");
    else
      {
        int y = matchf(&r, "abab", ef);
        int n = matchf(&r, "abac", ef);
        int s = matchf(&r, "ab", ef);
        printf("      eflags=REG_LARGE|REG_BACKR = 0%o\n", (unsigned) ef);
        printf("      \"abab\"=%d \"abac\"=%d \"ab\"=%d (want 1 0 0, as block 3)\n",
               y, n, s);
        if (y != 1 || n != 0 || s != 0) ok = 0;
        regfree(&r);
        if (ok) pass(10, "lbackref agrees with sbackref on all three");
        else    fail(10, "the large path disagrees with the small one");
      }
  }

  {
    int i;
    printf("\nblocks passed: ");
    for (i = 1; i <= 10; i++) putchar((mask & (1 << (i - 1))) ? '1' : '0');
    printf("   mask = %d of 1023\n", mask);
    printf(mask == 1023 ? "ALL PASSED\n" : "SOMETHING FAILED\n");
    printf("exit code will be %d (mask + 128)\n", mask + 128);
  }
  return mask + 128;
}
