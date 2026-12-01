/* envtest - the WarpOS environment fixes (N9, N10) and fdopen's fd guard
 *
 * Also reports whether the .init and .fini lists are walked at all.
 * Every block uses its own variable name, so no block can be fooled by state
 * another block left behind.  Exit code is a bitmask: all eleven pass = 2047.
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include <fcntl.h>
#include <unistd.h>
#include <reent.h>

#pragma pack(push,2)
#include <dos/dos.h>
#include <dos/var.h>
#include <proto/dos.h>
#pragma pack(pop)

static int mask = 0;

/* A .init and a .fini hook of this program's own, to find out whether either
   list is walked at all in a hunk executable the new ld wrote directly.  The
   .init hooks in the LIBRARY are known to run - __init_fd at 130 and
   __initamigapath at 160 both had visible effect in the glosstest run - but a
   hook in the program's own object is a different case, and no run has ever
   shown a .fini hook firing.

   220 for the .fini one: startupwos.c:269 is _exit(main(...)) and the
   __exitlist walk is inside _exit at :142, so the list runs after main; and
   callfuncs :167-192 descends by priority, so 220 goes before every existing
   hook, doexit at 210 included.  Nothing runs between the end of main and
   this hook, so a printf here stands where main's last printf stood.  */

static int init_hook_ran = 0;

static void probe_init (void)
{
  init_hook_ran = 1;
}

static void probe_fini (void)
{
  printf("\n.fini hook ran - the .fini list IS walked\n");
}

  static void *const __hunkctor_init_probe[2]
  __attribute__((section(".init"), used)) = { (void *) probe_init, (void *) 125 };
  static void *const __hunkctor_fini_probe[2]
  __attribute__((section(".fini"), used)) = { (void *) probe_fini, (void *) 220 };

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

int main(void)
{
  printf("envtest - the WarpOS environment fixes\n\n");

  /* ---------------------------------------------------------------- 1 ---- */
  printf("1. getenv() must reuse one buffer per name, not malloc a fresh one\n");
  {
    const char *want = "pointer_stability";
    char *p0, *p;
    int   i, same = 1;

    if (setenv("GT_E1", want, 1) != 0)
      fail(1, "setenv failed, cannot test");
    else if (!(p0 = getenv("GT_E1")))
      fail(1, "getenv returned NULL right after setenv");
    else
      {
        printf("      first call returned %p \"%s\"\n", (void *)p0, p0);
        for (i = 0; i < 1000; i++)
          if ((p = getenv("GT_E1")) != p0)
            { same = 0; printf("      call %d returned %p instead\n", i, (void *)p); break; }
        printf("      after 1000 calls   %p\n", (void *)getenv("GT_E1"));
        if (!same)
          fail(1, "a fresh buffer per call - this is the leak");
        else if (strcmp(p0, want))
          fail(1, "same pointer but the value is wrong");
        else
          pass(1, "one buffer, reused, value intact");
      }
  }

  /* ---------------------------------------------------------------- 2 ---- */
  printf("2. setenv() then getenv() must agree\n");
  {
    char *p;

    if (setenv("GT_E2", "agree", 1) != 0)
      fail(2, "setenv returned -1");
    else if (!(p = getenv("GT_E2")))
      fail(2, "getenv saw nothing - the two stores disagree");
    else if (strcmp(p, "agree"))
      { printf("      got \"%s\"\n", p); fail(2, "wrong value"); }
    else
      pass(2, "the value set is the value read back");
  }

  /* ---------------------------------------------------------------- 3 ---- */
  printf("3. overwriting with a LONGER value (the out-of-bounds write path)\n");
  {
    const char *lng = "a_considerably_longer_value_than_the_first_one";
    char *p;

    if (setenv("GT_E3", "short", 1) != 0)
      fail(3, "first setenv returned -1");
    else if (setenv("GT_E3", lng, 1) != 0)
      fail(3, "second setenv returned -1");
    else if (!(p = getenv("GT_E3")))
      fail(3, "getenv saw nothing after the overwrite");
    else if (strcmp(p, lng))
      { printf("      got \"%s\"\n", p); fail(3, "wrong value after overwrite"); }
    else
      pass(3, "longer value stored and read back, no corruption");
  }

  /* ---------------------------------------------------------------- 4 ---- */
  printf("4. unsetenv() must RETURN - this is the one that never terminated\n");
  {
    int rc;

    if (setenv("GT_E4", "doomed", 1) != 0)
      fail(4, "setenv returned -1");
    else
      {
        printf("      calling unsetenv...\n");
        rc = unsetenv("GT_E4");
        printf("      unsetenv returned %d\n", rc);
        if (rc != 0)
          fail(4, "unsetenv reported failure");
        else if (getenv("GT_E4") != NULL)
          fail(4, "returned, but the variable is still there");
        else
          pass(4, "returned, and the variable is gone");
      }
  }

  /* ---------------------------------------------------------------- 5 ---- */
  printf("5. setenv(..., 0) must leave an existing variable alone\n");
  {
    char *p;

    if (setenv("GT_E5", "first", 1) != 0)
      fail(5, "first setenv returned -1");
    else if (setenv("GT_E5", "second", 0) != 0)
      fail(5, "second setenv returned -1");
    else if (!(p = getenv("GT_E5")))
      fail(5, "getenv saw nothing");
    else if (strcmp(p, "first"))
      { printf("      got \"%s\"\n", p); fail(5, "rewrite=0 overwrote it anyway"); }
    else
      pass(5, "rewrite=0 honoured");
  }

  /* ---------------------------------------------------------------- 6 ---- */
  printf("6. setenv() must be visible through GetVar, i.e. it is a DOS var\n");
  {
    char buf[64];
    LONG len;

    if (setenv("GT_E6", "a_dos_variable", 1) != 0)
      fail(6, "setenv returned -1");
    else
      {
        len = GetVar((STRPTR)"GT_E6", (STRPTR)buf, (LONG)sizeof buf, GVF_BINARY_VAR);
        printf("      GetVar returned %ld, buffer \"%s\"\n", (long)len, len < 0 ? "" : buf);
        if (len < 0)
          fail(6, "GetVar does not see it - setenv wrote somewhere else");
        else if (strcmp(buf, "a_dos_variable"))
          fail(6, "GetVar sees a different value");
        else
          pass(6, "setenv writes the DOS variable store");
      }
  }

  /* ---------------------------------------------------------------- 7 ---- */
  printf("7. putenv() must work too - it routes through _setenv_r\n");
  {
    char  arg[] = "GT_E7=via_putenv";
    char *p;

    if (putenv(arg) != 0)
      fail(7, "putenv returned non-zero");
    else if (!(p = getenv("GT_E7")))
      fail(7, "getenv saw nothing after putenv");
    else if (strcmp(p, "via_putenv"))
      { printf("      got \"%s\"\n", p); fail(7, "wrong value"); }
    else
      pass(7, "putenv stored it and getenv read it back");
  }

  /* ---------------------------------------------------------------- 8 ---- */
  printf("8. bad arguments must be refused, not dereferenced\n");
  {
    int bad = 0, rc;

    if (getenv(NULL) != NULL)           { printf("      getenv(NULL) returned non-NULL\n");    bad = 1; }
    errno = 0; rc = setenv(NULL, "v", 1);
    printf("      setenv(NULL,\"v\")  = %d, errno=%d\n", rc, errno);
    if (rc != -1 || errno != EINVAL)    bad = 1;
    errno = 0; rc = setenv("GT=X", "v", 1);
    printf("      setenv(\"GT=X\",\"v\") = %d, errno=%d\n", rc, errno);
    if (rc != -1 || errno != EINVAL)    bad = 1;
    errno = 0; rc = setenv("GT_E8", NULL, 1);
    printf("      setenv(\"GT_E8\",NULL)= %d, errno=%d\n", rc, errno);
    if (rc != -1 || errno != EINVAL)    bad = 1;
    errno = 0; rc = unsetenv(NULL);
    printf("      unsetenv(NULL)     = %d, errno=%d\n", rc, errno);
    if (rc != -1 || errno != EINVAL)    bad = 1;

    if (bad) fail(8, "a bad argument was not refused as expected");
    else     pass(8, "all five refused with EINVAL, nothing crashed");
  }

  /* ---------------------------------------------------------------- 9 ---- */
  printf("9. the .init hook of this program itself must have run before main\n");
  {
    if (!init_hook_ran)
      fail(9, "the .init list did not reach this program's own object");
    else
      pass(9, "program-level .init hook ran before main");
  }
  printf("   (whether .fini is walked shows up AFTER the summary below)\n");

  /* --------------------------------------------------------------- 10 ---- */
  printf("10. fdopen() must refuse an out-of-range descriptor (N11)\n");
  {
    FILE *bad1, *bad2, *good;
    int   fd, ok = 1;

    errno = 0; bad1 = fdopen(100000, "r");
    printf("      fdopen(100000) = %p, errno=%d\n", (void *)bad1, errno);
    if (bad1 != NULL || errno != EBADF) ok = 0;

    errno = 0; bad2 = fdopen(-1, "r");
    printf("      fdopen(-1)     = %p, errno=%d\n", (void *)bad2, errno);
    if (bad2 != NULL || errno != EBADF) ok = 0;

    /* Positive control: a live descriptor must still work.  open() already
       put a FILE in __fp[fd], so fdopen takes the else at fdopen.c:103 and
       reuses that FILE rather than allocating a new one.  */
    fd = open("PROGDIR:gt_fd1", O_CREAT | O_TRUNC | O_RDWR, 0644);
    printf("      open returned %d\n", fd);
    if (fd < 0)
      ok = 0;
    else
      {
        good = fdopen(fd, "w+");
        printf("      fdopen(%d)      = %p, fileno=%d\n", fd, (void *)good,
               good ? fileno(good) : -1);
        if (!good || fileno(good) != fd)
          ok = 0;
        else
          {
            fputs("fdopen_works", good);
            if (fflush(good) != 0) ok = 0;
          }
        if (good) fclose(good); else close(fd);
        unlink("PROGDIR:gt_fd1");
      }

    if (ok) pass(10, "bad descriptors refused with EBADF, a live one still works");
    else    fail(10, "fdopen did not behave as the guard intends");
  }

  /* --------------------------------------------------------------- 11 ---- */
  printf("11. _printf_r must still work now that it takes the semaphore (N13)\n");
  {
    int n;

    n = _printf_r(_REENT, "      _printf_r printed this: %d and %s\n", 42, "ok");
    printf("      _printf_r returned %d\n", n);
    if (n <= 0)
      fail(11, "_printf_r returned no output count");
    else
      pass(11, "_printf_r printed and returned - no self-deadlock");
  }
  printf("   (one task only; real contention needs two, which this does not test)\n");

  /* tidy up every variable this probe created */
  unsetenv("GT_E1"); unsetenv("GT_E2"); unsetenv("GT_E3");
  unsetenv("GT_E5"); unsetenv("GT_E6"); unsetenv("GT_E7");

  {
    int i;
    printf("\nblocks passed: ");
    for (i = 1; i <= 11; i++) putchar((mask & (1 << (i - 1))) ? '1' : '0');
    printf("   mask = %d of 2047\n", mask);
    printf(mask == 2047 ? "ALL PASSED\n" : "SOMETHING FAILED\n");
  }
  return mask;
}
