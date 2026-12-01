/* gvar2test - unsetenv() when the name exists in BOTH scopes
 *
 * gvartest (mask 31, 1 Dec) established that DeleteVar(name, 0) removes a
 * GLOBAL variable when only the global exists.  That is not the shape this
 * code actually produces, and the first probe did not test the one that is:
 *
 *   _setenv_r:97   SetVar(name, value, -1, LV_VAR)      <- always a LOCAL,
 *                  with no scope flag and no check for an existing global
 *   _unsetenv_r:201 DeleteVar(name, LV_VAR);            <- ONE call, result
 *                  discarded on purpose
 *
 * So after setenv() on a name that already exists globally in ENV:, the name
 * exists TWICE - new value local, old value global.  getenv reads through
 * GetVar with flags 0, which searches local then global.  If one DeleteVar
 * call removes only one of the two entries, then:
 *
 *     unsetenv(name) returns 0
 *     getenv(name)   returns the OLD GLOBAL VALUE
 *
 * which is worse than the case already tested: not merely "still set", but
 * silently reverted to a different value.
 *
 * THE AUTODOC SETTLED IT WITHOUT A RUN, so :201 is already fixed and this
 * probe validates the fix rather than hunting the defect.  DeleteVar INPUTS:
 * "The default (control=LV_VAR) is to delete a local variable first, if one
 * is found, otherwise delete a global variable" - one entry per call.  The
 * fix is two calls, GVF_LOCAL_ONLY then GVF_GLOBAL_ONLY.
 *
 * So the two blocks that matter say different things:
 *   block 2  unsetenv must now clear BOTH scopes      -> the fix works
 *   block 3  raw DeleteVar(name, 0), counted          -> the defect was real,
 *            and it should need TWO calls to clear both, measured here on
 *            hardware rather than taken from the autodoc
 *
 * Whether this is reachable in real use: a global in ENV: is ordinary (the
 * startup-sequence sets them), and any program doing setenv() on such a name
 * lands in it without doing anything unusual.
 *
 * WHAT THIS TOUCHES: globals are files in ENV:.  This creates GW_B1, GW_B2 and
 * GW_C1 there and block 5 removes them and proves ENV: is clean.  GVF_SAVE_VAR
 * (0x1000) is never passed, so nothing reaches ENVARC: and nothing survives a
 * reboot even if cleanup failed.
 *
 * Measured in gvartest and relied on here: SetVar and DeleteVar return -1
 * (DOSTRUE) on SUCCESS, so every test below is written against zero/non-zero,
 * never against 1.
 *
 * Exit code is a bitmask: all five pass = 31.
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>

#pragma pack(push,2)
#include <dos/dos.h>
#include <dos/var.h>
#include <proto/dos.h>
#pragma pack(pop)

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

/* Buffer zeroed first: GVF_BINARY_VAR does not promise a terminator and this
   prints the result as a string.  Returns GetVar's length, < 0 = not found. */
static long readvar(const char *name, long flags, const char *scope)
{
  char buf[128];
  long len;

  memset(buf, 0, sizeof buf);
  len = (long) GetVar((STRPTR) name, (STRPTR) buf, (LONG) sizeof buf - 1,
                      (LONG) flags);
  printf("      GetVar(\"%s\", %-11s) = %3ld  \"%s\"\n",
         name, scope, len, len < 0 ? "" : buf);
  return len;
}

/* Put a global there, reported.  Non-zero return = created. */
static int make_global(const char *name, const char *value)
{
  BOOL set = SetVar((STRPTR) name, (STRPTR) value, -1,
                    (LONG) (LV_VAR | GVF_GLOBAL_ONLY));
  printf("      SetVar(\"%s\", \"%s\", GLOBAL_ONLY) = %d\n",
         name, value, (int) set);
  return set ? 1 : 0;
}

int main(void)
{
  printf("gvar2test - unsetenv() with the name in BOTH scopes\n\n");

  /* ---------------------------------------------------------------- 1 ---- */
  printf("1. precondition: setenv() over an existing global must leave the\n");
  printf("   name in both scopes, with getenv seeing the LOCAL one\n");
  {
    char *p;
    long  g, l;
    int   ok = 1;

    if (!make_global("GW_B1", "old_global"))
      {
        printf("      cannot create a global - is ENV: assigned?\n");
        ok = 0;
      }
    else if (setenv("GW_B1", "new_local", 1) != 0)
      {
        printf("      setenv returned -1, errno=%d\n", errno);
        ok = 0;
      }
    else
      {
        g = readvar("GW_B1", GVF_GLOBAL_ONLY | GVF_BINARY_VAR, "GLOBAL_ONLY");
        l = readvar("GW_B1", GVF_LOCAL_ONLY  | GVF_BINARY_VAR, "LOCAL_ONLY");
        p = getenv("GW_B1");
        printf("      getenv = %s\n", p ? p : "NULL");

        if (l < 0)
          {
            printf("      no LOCAL entry - SetVar(LV_VAR) did not create one,\n");
            printf("      so this whole shape does not arise and 2 is void\n");
            ok = 0;
          }
        else if (g < 0)
          {
            printf("      the GLOBAL is gone - SetVar overwrote it instead of\n");
            printf("      adding a local, so this shape does not arise either\n");
            ok = 0;
          }
        else if (!p || strcmp(p, "new_local") != 0)
          {
            printf("      getenv does not return the local value\n");
            ok = 0;
          }
        else
          printf("      both entries exist and the local one wins\n");
      }

    if (ok) pass(1, "name present in both scopes, getenv sees the local");
    else    fail(1, "the two-scope shape did not come about - 2 proves nothing");
  }

  /* ---------------------------------------------------------------- 2 ---- */
  printf("\n2. THE QUESTION: one unsetenv() must clear the name completely\n");
  {
    char *p;
    long  g, l, b;
    int   rc, ok = 1;

    rc = unsetenv("GW_B1");
    printf("      unsetenv(\"GW_B1\") returned %d, errno=%d\n", rc, errno);

    p = getenv("GW_B1");
    printf("      getenv = %s\n", p ? p : "NULL");
    g = readvar("GW_B1", GVF_GLOBAL_ONLY | GVF_BINARY_VAR, "GLOBAL_ONLY");
    l = readvar("GW_B1", GVF_LOCAL_ONLY  | GVF_BINARY_VAR, "LOCAL_ONLY");
    b = readvar("GW_B1", GVF_BINARY_VAR,                   "both");

    if (rc != 0)
      {
        printf("      unsetenv reported failure, which :197-200 says it\n");
        printf("      should not do for a name that is merely absent\n");
        ok = 0;
      }

    if (p != NULL || b >= 0)
      {
        printf("      *** THE NAME IS STILL DEFINED after a successful\n");
        printf("      unsetenv.  getenv now returns \"%s\"",
               p ? p : "(null)");
        if (p && strcmp(p, "old_global") == 0)
          printf(" - the OLD GLOBAL VALUE,\n      so unsetenv silently REVERTED it");
        printf("\n");
        printf("      surviving scope: global=%s local=%s\n",
               g >= 0 ? "YES" : "no", l >= 0 ? "YES" : "no");
        printf("      -> setenv_r.c:201 must clear both scopes\n");
        ok = 0;
      }
    else
      printf("      gone from both scopes with one call\n");

    if (ok) pass(2, "one DeleteVar cleared local and global together");
    else    fail(2, "unsetenv returned 0 and the name is still defined");
  }

  /* ---------------------------------------------------------------- 3 ---- */
  printf("\n3. how many DeleteVar(name, 0) calls does it take to clear both?\n");
  printf("   this says what the fix is: a loop, or a flag, or nothing\n");
  {
    int ok = 1;

    if (!make_global("GW_B2", "old_global") || setenv("GW_B2", "new_local", 1) != 0)
      {
        fail(3, "could not set the name up in both scopes - nothing measured");
      }
    else
      {
        int  i, cleared = 0;
        long del;

        for (i = 1; i <= 4; i++)
          {
            del = (long) DeleteVar((STRPTR) "GW_B2", (ULONG) LV_VAR);
            printf("      call %d: DeleteVar(flags=0) = %ld", i, del);
            if (readvar("GW_B2", GVF_BINARY_VAR, "both") < 0)
              {
                printf("      cleared after %d call%s\n", i, i == 1 ? "" : "s");
                cleared = i;
                break;
              }
          }

        if (cleared == 0)
          {
            printf("      STILL set after 4 calls - a loop is not the fix\n");
            ok = 0;
          }
        else if (cleared > 1)
          printf("      -> one call is not enough; %d were needed\n", cleared);

        if (ok) pass(3, "measured how many calls clear both scopes");
        else    fail(3, "repeated DeleteVar does not clear it at all");
      }
  }

  /* ---------------------------------------------------------------- 4 ---- */
  printf("\n4. control: setenv(name, v, 0) must leave an existing GLOBAL alone\n");
  printf("   (rewrite==0 checks existence with GetVar flags 0, i.e. both scopes)\n");
  {
    char *p;
    int   rc, ok = 1;

    if (!make_global("GW_C1", "keep_me"))
      {
        fail(4, "could not create the global - nothing measured");
      }
    else
      {
        rc = setenv("GW_C1", "must_not_appear", 0);
        printf("      setenv(..., rewrite=0) returned %d\n", rc);
        p = getenv("GW_C1");
        printf("      getenv = %s\n", p ? p : "NULL");
        readvar("GW_C1", GVF_LOCAL_ONLY | GVF_BINARY_VAR, "LOCAL_ONLY");

        if (rc != 0 || !p || strcmp(p, "keep_me") != 0)
          ok = 0;

        if (ok) pass(4, "rewrite=0 honoured against a global");
        else    fail(4, "rewrite=0 overwrote or failed against a global");
      }
  }

  /* ---------------------------------------------------------------- 5 ---- */
  printf("\n5. cleanup: every name this probe made must be gone from ENV:\n");
  {
    static const char *const names[3] = { "GW_B1", "GW_B2", "GW_C1" };
    int i, ok = 1;

    for (i = 0; i < 3; i++)
      {
        long dl, dg, left;

        dl = (long) DeleteVar((STRPTR) names[i],
                              (ULONG) (LV_VAR | GVF_LOCAL_ONLY));
        dg = (long) DeleteVar((STRPTR) names[i],
                              (ULONG) (LV_VAR | GVF_GLOBAL_ONLY));
        left = readvar(names[i], GVF_BINARY_VAR, "both");
        printf("      %-6s local=%ld global=%ld, still present: %s\n",
               names[i], dl, dg, left >= 0 ? "YES" : "no");
        if (left >= 0)
          ok = 0;
      }

    if (ok) pass(5, "ENV: is clean - nothing of this probe is left behind");
    else    fail(5, "something is STILL in ENV: - names begin GW_, remove by hand");
  }

  {
    int i;
    printf("\nblocks passed: ");
    for (i = 1; i <= 5; i++) putchar((mask & (1 << (i - 1))) ? '1' : '0');
    printf("   mask = %d of 31\n", mask);
    printf(mask == 31 ? "ALL PASSED\n" : "SOMETHING FAILED\n");
  }
  return mask;
}
