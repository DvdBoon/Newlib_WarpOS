# -*- coding: utf-8 -*-
"""Validate errnoaudit.py against answers already established by reading.

An instrument not tested against known answers is what went wrong four times in
this work: a cmp count that could not see gcc's branchless subfic/subfe, a .bss
claim for a static gcc had already dropped, a per-file errno count that flagged
the correct select.c, and an archive-member comparison against an unstripped
object. So the instrument is tested before it is believed.
"""
import os
import sys

sys.path.insert(0, '/mnt/d/tmp')
import errnoaudit as A

SRC = A.SRC

# (file, expect_hard, expect_via, why -- each established by READING)
CASES = [
    ('select.c', 0, None,
     'PROVED CORRECT 30 Nov: :124 arms errno = EBADF before all three '
     'scanning loops, the five bare "return -1" inherit it. The case that '
     'killed the per-file count -- it must come out with NO hard gaps.'),
    ('usleep.c', 0, None,
     'FIXED 7b4e20a. Both failure returns sit in the same if-block as their '
     'own errno assignment -- the commonest correct shape in the directory.'),
    ('pclose.c', 0, None,
     'FIXED 7b4e20a. :19-20 sets EBADF then returns; the other -1 follows '
     'if (fclose(fp) != 0), so fclose is what set errno.'),
    ('chmod.c', 0, None,
     'chmod.c:27 sets EACCES, __seterrno() covers the DOS failure. Read '
     'during the mode_t population.'),
    ('socketselect.c', 0, None,
     'READ 30 Nov: :21-22 sets errno = Errno() on the WaitSelect failure, '
     'and the no-library path returns 0, which is success, not a failure '
     'return.'),
    ('dup.c', 0, None,
     'FIXED 7b4e20a: EBADF at the top, Errno() on the Dup2Socket failure, '
     'and __sfp/getfd set their own ENOMEM.'),
]


def main():
    ok = True
    for f, want_hard, want_via, why in CASES:
        rows = A.audit(os.path.join(SRC, f))
        hard = [r for r in rows if r[3] == 'HARD']
        via = [r for r in rows if r[3] == 'VIA-CALL']
        good = (len(hard) == want_hard)
        if want_via is not None:
            good = good and (len(via) == want_via)
        if not good:
            ok = False
        print('%s %-16s hard=%d (want %d)  via=%d'
              % ('ok  ' if good else 'FAIL', f, len(hard), want_hard, len(via)))
        print('      %s' % why)
        for fn, line, val, bucket, detail in hard + via:
            print('        %-8s %s() :%d return %s  -- %s'
                  % (bucket, fn, line, val, detail))
    print('')
    print('validation %s' % ('PASSED' if ok else 'FAILED'))
    return 0 if ok else 1


if __name__ == '__main__':
    sys.exit(main())
