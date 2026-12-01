/* gvartest - does unsetenv() report success while the variable is still there?
 *
 * newlib/stdlib/setenv_r.c:201 is
 *
 *     DeleteVar ((STRPTR) name, LV_VAR);
 *
 * LV_VAR is 0 (dos/var.h:38), so that call passes NO scope flag.  getenv's
 * WARPUP arm reads through GetVar with flags 0, and GetVar with flags 0
 * searches LOCAL then GLOBAL.  So if DeleteVar without GVF_GLOBAL_ONLY cannot
 * remove a global variable, then for a name that exists globally:
 *
 *     unsetenv(name) returns 0        - it discards DeleteVar's result on
 *                                       purpose, justified at :197-200
 *     getenv(name)   still finds it   - because GetVar still finds it
 *
 * which is unsetenv reporting success without unsetting.  Whether DeleteVar
 * touches globals without GVF_GLOBAL_ONLY is dos.library behaviour that the
 * headers do not state, so it is measured here instead of argued.
 *
 * Blocks 3 and 4 are the pair that answers it.  They use DIFFERENT names so
 * neither can be fooled by what the other left behind:
 *
 *     3   global GV_G3, removed via unsetenv    -> DeleteVar(name, 0)
 *     4   global GV_G4, removed by hand         -> DeleteVar(name, 0x100)
 *
 * If 3 fails and 4 passes, the defect is real and the fix is the flag.
 * If 3 passes, DeleteVar reaches globals without it and both halves are fine.
 *
 * WHAT THIS TOUCHES ON YOUR MACHINE: a global DOS variable is a file in ENV:.
 * This probe creates four of them (GV_G2, GV_G3, GV_G4 global, GV_L1 local)
 * and block 5 removes every one and then proves ENV: is clean again.  It does
 * NOT pass GVF_SAVE_VAR (0x1000), the flag that would also write ENVARC:, so
 * nothing it creates survives a reboot even if cleanup were to fail.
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

/* GetVar, reported.  Buffer zeroed first, because GVF_BINARY_VAR does not
   promise a terminator and this prints the result as a string.  Returns the
   length GetVar gave, < 0 meaning the name was not found in that scope.  */
static long readvar(const char *name, long flags, const char *scope)
{
  char buf[128];
  long len;

  memset(buf, 0, sizeof buf);
  len = (long) GetVar((STRPTR) name, (STRPTR) buf, (LONG) sizeof buf - 1,
                      (LONG) flags);
  printf("      GetVar(\"%s\", flags=0x%lx %-12s) = %3ld  \"%s\"\n",
         name, flags, scope, len, len < 0 ? "" : buf);
  return len;
}

int main(void)
{
  printf("gvartest - unsetenv() against a GLOBAL variable\n");
  printf("LV_VAR=%d  GVF_GLOBAL_ONLY=0x%x  GVF_LOCAL_ONLY=0x%x"
         "  GVF_BINARY_VAR=0x%x\n\n",
         LV_VAR, GVF_GLOBAL_ONLY, GVF_LOCAL_ONLY, GVF_BINARY_VAR);

  /* ---------------------------------------------------------------- 1 ---- */
  printf("1. control: the LOCAL path must work end to end\n");
  {
    char *p;
    int   rc, ok = 1;

    if (setenv("GV_L1", "local_value", 1) != 0)
      {
        printf("      setenv returned -1, errno=%d\n", errno);
        ok = 0;
      }
    else if (!(p = getenv("GV_L1")) || strcmp(p, "local_value") != 0)
      {
        printf("      getenv gave \"%s\" right after setenv\n", p ? p : "(null)");
        ok = 0;
      }
    else
      {
        printf("      setenv then getenv: \"%s\"\n", p);
        readvar("GV_L1", GVF_LOCAL_ONLY | GVF_BINARY_VAR, "LOCAL_ONLY");

        rc = unsetenv("GV_L1");
        printf("      unsetenv returned %d\n", rc);
        p = getenv("GV_L1");
        printf("      getenv after unsetenv: %s\n", p ? p : "NULL");
        if (rc != 0 || p != NULL)
          ok = 0;
        if (readvar("GV_L1", GVF_LOCAL_ONLY | GVF_BINARY_VAR, "LOCAL_ONLY") >= 0)
          ok = 0;
      }

    if (ok) pass(1, "local: set, read, unset, gone");
    else    fail(1, "the local path itself is broken - blocks 3 and 4 mean nothing");
  }

  /* ---------------------------------------------------------------- 2 ---- */
  printf("\n2. precondition: a GLOBAL variable must be creatable and getenv\n");
  printf("   must see it, or the defect in 3 cannot occur at all\n");
  {
    BOOL  set;
    char *p;
    int   ok = 1;

    set = SetVar((STRPTR) "GV_G2", (STRPTR) "global_value", -1,
                 (LONG) (LV_VAR | GVF_GLOBAL_ONLY));
    printf("      SetVar(GLOBAL_ONLY) returned %d\n", (int) set);
    if (!set)
      {
        printf("      cannot create a global variable - is ENV: assigned?\n");
        printf("      with no global variable there is nothing to test\n");
        ok = 0;
      }
    else
      {
        readvar("GV_G2", GVF_GLOBAL_ONLY | GVF_BINARY_VAR, "GLOBAL_ONLY");
        readvar("GV_G2", GVF_LOCAL_ONLY  | GVF_BINARY_VAR, "LOCAL_ONLY");
        readvar("GV_G2", GVF_BINARY_VAR,                   "both");

        p = getenv("GV_G2");
        printf("      getenv(\"GV_G2\") = %s\n", p ? p : "NULL");
        if (!p || strcmp(p, "global_value") != 0)
          {
            printf("      getenv does NOT see a global variable, so unsetenv\n");
            printf("      cannot leave one visible either - block 3 is void\n");
            ok = 0;
          }
      }

    if (ok) pass(2, "global created and getenv reads it - the defect is possible");
    else    fail(2, "precondition absent - read 3's numbers, do not trust its verdict");
  }

  /* ---------------------------------------------------------------- 3 ---- */
  printf("\n3. THE QUESTION: unsetenv() on a global - DeleteVar(name, 0)\n");
  {
    BOOL  set;
    char *p;
    long  g, l, b;
    int   rc, ok = 1;

    set = SetVar((STRPTR) "GV_G3", (STRPTR) "still_here", -1,
                 (LONG) (LV_VAR | GVF_GLOBAL_ONLY));
    printf("      SetVar(GLOBAL_ONLY) returned %d\n", (int) set);
    if (!set)
      {
        fail(3, "could not create the global variable - nothing measured");
      }
    else
      {
        rc = unsetenv("GV_G3");
        printf("      unsetenv(\"GV_G3\") returned %d, errno=%d\n", rc, errno);

        p = getenv("GV_G3");
        printf("      getenv(\"GV_G3\")  = %s\n", p ? p : "NULL");
        g = readvar("GV_G3", GVF_GLOBAL_ONLY | GVF_BINARY_VAR, "GLOBAL_ONLY");
        l = readvar("GV_G3", GVF_LOCAL_ONLY  | GVF_BINARY_VAR, "LOCAL_ONLY");
        b = readvar("GV_G3", GVF_BINARY_VAR,                   "both");

        if (p != NULL || g >= 0 || b >= 0)
          {
            printf("      the variable SURVIVED a successful unsetenv\n");
            printf("      -> setenv_r.c:201 needs GVF_GLOBAL_ONLY\n");
            ok = 0;
          }
        else
          printf("      gone from every scope - DeleteVar reaches globals\n");

        if (rc != 0)
          {
            printf("      and unsetenv reported failure, which its own\n");
            printf("      comment at :197-200 says it should not\n");
            ok = 0;
          }
        (void) l;

        if (ok) pass(3, "unsetenv removed the global - no defect");
        else    fail(3, "unsetenv returned success and the variable is still there");
      }
  }

  /* ---------------------------------------------------------------- 4 ---- */
  printf("\n4. the same removal BY HAND with the flag - DeleteVar(name, 0x100)\n");
  printf("   this says whether the flag is the difference, i.e. what the fix is\n");
  {
    BOOL set;
    long del;
    long g, b;
    int  ok = 1;

    set = SetVar((STRPTR) "GV_G4", (STRPTR) "delete_me", -1,
                 (LONG) (LV_VAR | GVF_GLOBAL_ONLY));
    printf("      SetVar(GLOBAL_ONLY) returned %d\n", (int) set);
    if (!set)
      {
        fail(4, "could not create the global variable - nothing measured");
      }
    else
      {
        readvar("GV_G4", GVF_BINARY_VAR, "both");

        del = (long) DeleteVar((STRPTR) "GV_G4",
                               (ULONG) (LV_VAR | GVF_GLOBAL_ONLY));
        printf("      DeleteVar(flags=0x%x) returned %ld\n",
               LV_VAR | GVF_GLOBAL_ONLY, del);

        g = readvar("GV_G4", GVF_GLOBAL_ONLY | GVF_BINARY_VAR, "GLOBAL_ONLY");
        b = readvar("GV_G4", GVF_BINARY_VAR,                   "both");
        printf("      getenv(\"GV_G4\")  = %s\n",
               getenv("GV_G4") ? getenv("GV_G4") : "NULL");

        if (del == 0 || g >= 0 || b >= 0)
          {
            printf("      the flag does not remove it either - the fix is\n");
            printf("      NOT simply GVF_GLOBAL_ONLY, look further\n");
            ok = 0;
          }

        if (ok) pass(4, "DeleteVar with GVF_GLOBAL_ONLY does remove a global");
        else    fail(4, "even the explicit flag left it in place");
      }
  }

  /* ---------------------------------------------------------------- 5 ---- */
  printf("\n5. cleanup: every variable this probe made must be gone from ENV:\n");
  {
    static const char *const names[4] = { "GV_L1", "GV_G2", "GV_G3", "GV_G4" };
    int i, ok = 1;

    for (i = 0; i < 4; i++)
      {
        long dg, dl, left;

        dl = (long) DeleteVar((STRPTR) names[i],
                              (ULONG) (LV_VAR | GVF_LOCAL_ONLY));
        dg = (long) DeleteVar((STRPTR) names[i],
                              (ULONG) (LV_VAR | GVF_GLOBAL_ONLY));
        left = readvar(names[i], GVF_BINARY_VAR, "both");
        printf("      %-6s DeleteVar local=%ld global=%ld, still present: %s\n",
               names[i], dl, dg, left >= 0 ? "YES" : "no");
        if (left >= 0)
          ok = 0;
      }

    if (ok) pass(5, "ENV: is clean - nothing of this probe is left behind");
    else    fail(5, "something is STILL in ENV: - names begin GV_, remove by hand");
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
