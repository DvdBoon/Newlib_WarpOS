/* modetest - does open()'s mode argument reach the file? (N15)
 *
 * reent.h:237 declares _amode but findfp.c:110 and :245 only ever set it to 0,
 * and close.c never tested the FDFL_MODESET bit that open.c set for it, so the
 * mode passed to open() was dropped.  open.c now stores
 * __get_masked_prot(mode) in _amode and close.c recovers the name with
 * NameFromFH before Close and calls __set_prot after.
 *
 * The default umask is S_IWGRP|S_IWOTH = 0022 (prot.c:18), so 0666 should
 * land as 0644 while 0640 and 0400 pass through unchanged.
 *
 * Block 1 writes to the file BEFORE closing it: that is the case open.c:200-201
 * warned about, where setting the protection too early would have taken our own
 * write access away.
 *
 * Exit code is a bitmask; all four pass = 15.
 */

#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include <fcntl.h>
#include <unistd.h>
#include <sys/stat.h>

static int mask = 0;

static void check(int bit, const char *path, mode_t want, int writefirst)
{
  struct stat st;
  int  fd;
  mode_t got;

  remove(path);
  errno = 0;
  if ((fd = open(path, O_CREAT | O_WRONLY | O_TRUNC, want)) < 0)
    {
      printf("    FAIL  open(%04o) returned -1, errno=%d\n", (unsigned)want, errno);
      return;
    }
  if (writefirst && write(fd, "written while open\n", 19) != 19)
    {
      printf("    FAIL  could not write to the file while it was open\n");
      close(fd);
      return;
    }
  if (close(fd) != 0)
    {
      printf("    FAIL  close returned -1, errno=%d\n", errno);
      return;
    }
  if (stat(path, &st) != 0)
    {
      printf("    FAIL  stat returned -1, errno=%d\n", errno);
      return;
    }
  got = st.st_mode & 07777;
  printf("    asked %04o, umask 0022 -> expect %04o, stat says %04o\n",
         (unsigned)want, (unsigned)(want & ~0022), (unsigned)got);
  if (got == (want & ~0022))
    {
      mask |= (1 << (bit - 1));
      printf("    PASS\n");
    }
  else
    printf("    FAIL  mode not applied\n");
  remove(path);
}

int main(void)
{
  printf("modetest - open()'s mode must reach the file (N15)\n\n");

  printf("1. open(0640), write while open, close\n");
  check(1, "PROGDIR:mt_a", 0640, 1);

  printf("2. open(0666) - umask 0022 should make it 0644\n");
  check(2, "PROGDIR:mt_b", 0666, 0);

  printf("3. open(0400) - read only\n");
  check(3, "PROGDIR:mt_c", 0400, 0);

  printf("4. open(0600)\n");
  check(4, "PROGDIR:mt_d", 0600, 0);

  {
    int i;
    printf("\nblocks passed: ");
    for (i = 1; i <= 4; i++) putchar((mask & (1 << (i - 1))) ? '1' : '0');
    printf("   mask = %d of 15\n", mask);
    printf(mask == 15 ? "ALL PASSED\n" : "SOMETHING FAILED\n");
  }
  return mask;
}
