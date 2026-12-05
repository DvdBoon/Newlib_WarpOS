/*
 * scandir()/alphasort() test for the WarpOS port.
 * One numbered block per behaviour; each prints as it finishes.
 * Returns the bitmask + 128 so the Shell RC carries the result.
 *
 * Writes nothing.  Scans PROGDIR: (tools save to PROGDIR:, never RAM:).
 */
#include <dirent.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>

static int score = 0;
static void done(int bit, int ok, const char *what)
{
    printf("  %2d %-4s %s\n", bit, ok ? "OK" : "FAIL", what);
    fflush(stdout);
    if (ok) score |= (1 << (bit - 1));
}

static int no_dots(const struct dirent *d) { return d->d_name[0] != '.'; }
static int reject_all(const struct dirent *d) { (void)d; return 0; }

static void release(struct dirent **l, int n)
{
    int i;
    if (!l) return;
    for (i = 0; i < n; ++i) free(l[i]);
    free(l);
}

int main(void)
{
    struct dirent **all = NULL, **filt = NULL, **sorted = NULL, **none = NULL;
    int nall = -1, nfilt = -1, nsorted = -1, nnone = -1;
    int i, ok;

    printf("scandir/alphasort test, scanning PROGDIR:\n");
    fflush(stdout);

    /* 1 -- scandir with no filter and no comparator */
    nall = scandir("PROGDIR:", &all, NULL, NULL);
    done(1, (nall >= 0) && (all != NULL), "scandir(NULL filter, NULL comparator) >= 0");
    printf("      entries: %d\n", nall);
    fflush(stdout);

    /* 2 -- every returned name is non-empty and NUL-terminated within d_name */
    ok = (nall >= 0);
    for (i = 0; ok && i < nall; ++i) {
        size_t len = strlen(all[i]->d_name);
        if ((len == 0) || (len > 255)) ok = 0;
    }
    done(2, ok, "every name non-empty and NUL-terminated");

    /* 3 -- a filter that rejects everything gives 0 */
    nnone = scandir("PROGDIR:", &none, reject_all, NULL);
    done(3, (nnone == 0), "filter rejecting all gives 0");

    /* 4 -- the filter is honoured: no dot-names survive, and count <= all */
    nfilt = scandir("PROGDIR:", &filt, no_dots, NULL);
    ok = (nfilt >= 0) && (nfilt <= nall);
    for (i = 0; ok && i < nfilt; ++i)
        if (filt[i]->d_name[0] == '.') ok = 0;
    done(4, ok, "filter honoured, no dot-names, count <= unfiltered");
    printf("      filtered: %d of %d\n", nfilt, nall);
    fflush(stdout);

    /* 5 -- alphasort really sorts: non-descending by strcoll */
    nsorted = scandir("PROGDIR:", &sorted, no_dots, alphasort);
    ok = (nsorted == nfilt);
    for (i = 1; ok && i < nsorted; ++i)
        if (strcoll(sorted[i - 1]->d_name, sorted[i]->d_name) > 0) ok = 0;
    done(5, ok, "alphasort gives non-descending strcoll order");
    if (nsorted > 0) {
        printf("      first:");
        for (i = 0; i < nsorted && i < 4; ++i) printf(" %s", sorted[i]->d_name);
        printf("\n");
        fflush(stdout);
    }

    /* 6 -- sorting does not change the set, only the order */
    ok = (nsorted == nfilt);
    if (ok) {
        int j, found;
        for (i = 0; ok && i < nfilt; ++i) {
            found = 0;
            for (j = 0; j < nsorted; ++j)
                if (!strcmp(filt[i]->d_name, sorted[j]->d_name)) { found = 1; break; }
            if (!found) ok = 0;
        }
    }
    done(6, ok, "sorted set equals unsorted set");

    /* 7 -- a directory that does not exist gives -1 */
    {
        struct dirent **bad = NULL;
        int n = scandir("PROGDIR:no_such_drawer_here", &bad, NULL, NULL);
        done(7, (n == -1), "non-existent directory gives -1");
        if (n > 0) release(bad, n);
    }

    /* 8 -- NULL namelist is rejected with EINVAL, not a crash */
    errno = 0;
    {
        int n = scandir("PROGDIR:", NULL, NULL, NULL);
        done(8, (n == -1) && (errno == EINVAL), "NULL namelist -> -1 / EINVAL");
        printf("      errno: %d\n", errno);
        fflush(stdout);
    }

    /* 9 -- alphasort called directly, both orders */
    if (nsorted >= 2) {
        const struct dirent *a = sorted[0], *b = sorted[nsorted - 1];
        int fwd = alphasort(&a, &b);
        int rev = alphasort(&b, &a);
        ok = ((fwd <= 0) && (rev >= 0)) && !((fwd == 0) != (rev == 0));
        done(9, ok, "alphasort antisymmetric on two real names");
    } else {
        done(9, 1, "alphasort antisymmetric (skipped, under 2 entries)");
    }

    /* 10 -- free everything; a bad free would halt before the next line */
    release(all, nall > 0 ? nall : 0);
    release(filt, nfilt > 0 ? nfilt : 0);
    release(sorted, nsorted > 0 ? nsorted : 0);
    release(none, 0);
    done(10, 1, "all allocations freed without a halt");

    printf("\nscore %d of 1023\n", score);
    fflush(stdout);
    return score + 128;
}
