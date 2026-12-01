# -*- coding: utf-8 -*-
"""Pass B, redesigned after its first version failed its known answer.

WHAT FAILED. I classified functions by the SET of constants they return and
flagged int functions returning 0 but never -1. The known answer -- symlink.c
at 0c95b85, which returned 0 on failure -- returns BOTH -1 and 0, so the rule
skipped it. The value set was never the signal.

WHAT THE SIGNAL ACTUALLY IS, from reading that file:

    20  int _symlink (const char *path1, const char *path2)
    21  {
    22    int result = -1;              <- declared, NEVER USED
    ...
    31    if ((path1=__amigapath(path1))!=NULL)     <- SUCCESS test, no else
    32      {
    33      if ((path2=__amigapath(path2))!=NULL)   <- SUCCESS test, no else
    ...
    42      }
    43  return 0;                       <- reached by SKIPPING the work

A guard written as "if (it worked) { do the work }" with no else leaves the
failure path falling through to whatever follows -- and here that is a success
return. The current file inverts every test into "if (it failed) return -1",
which is why it is correct now.

B2  a function whose LAST return is a success constant, which also has at least
    one no-else SUCCESS-test if wrapping work. Reported for reading.
B3  a pointer-returning function that returns a bare 0.

B1 is not here: it is -Wunused-variable on a status-named variable, which is a
compile and lives in the shell script. That is the instrument that actually
caught symlink.c, and it is cheap, so it runs over all 106 sources.
"""
import io
import os
import re
import subprocess
import sys
import tempfile

sys.path.insert(0, '/mnt/d/tmp')
from errnoaudit2 import (SRC, REPO, strip_comments, functions, git_version)

# "if (something succeeded)" -- entering the block is the good case.
SUCCESS_TEST = re.compile(
    r'\bif\s*\(\s*(?!.*(==\s*NULL|==\s*0\b|<\s*0\b|==\s*-\s*1|!\s*\w))'
    r'.*(!=\s*NULL|!=\s*0\b|>=\s*0\b|>\s*0\b|=\s*\w+\s*\([^)]*\)\s*\))')
RETURN = re.compile(r'\breturn\b\s*([^;]*);')
SUCCESS_VAL = ('0', '0L')


def analyse(src, files=None):
    b2, b3 = [], []
    names = files if files else sorted(f for f in os.listdir(src)
                                       if f.endswith('.c'))
    for f in names:
        text = strip_comments(io.open(os.path.join(src, f), encoding='utf-8',
                                      errors='replace').read())
        lines = text.split('\n')
        for rt, name, lo, hi in functions(text):
            rets = []
            for p in range(lo - 1, hi):
                for m in RETURN.finditer(lines[p]):
                    rets.append((p + 1, m.group(1).strip()))
            if not rets:
                continue
            ptr = '*' in rt
            last_line, last_val = rets[-1]

            # ---- B3: a pointer function handing back a bare 0 -----------
            if ptr and last_val == '0':
                b3.append((f, name, rt, last_line, last_val))
            for ln, v in rets:
                if ptr and v == '0' and ln != last_line:
                    b3.append((f, name, rt, ln, v))

            # ---- B2: success fall-through -------------------------------
            if last_val not in SUCCESS_VAL:
                continue
            if not any(v not in SUCCESS_VAL and v != '' for _, v in rets):
                continue        # no failure return at all: nothing to fall to
            guards = []
            for p in range(lo - 1, hi):
                if SUCCESS_TEST.search(lines[p]):
                    # does an else follow this if's block?
                    depth, has_else, j = 0, False, p
                    started = False
                    while j < hi:
                        depth += lines[j].count('{') - lines[j].count('}')
                        if lines[j].count('{'):
                            started = True
                        if started and depth <= 0:
                            tail = lines[j]
                            if re.search(r'\belse\b', tail) or (
                                    j + 1 < hi
                                    and re.match(r'\s*else\b', lines[j + 1])):
                                has_else = True
                            break
                        j += 1
                    if not has_else:
                        guards.append(p + 1)
            if guards:
                b2.append((f, name, last_line, last_val, guards))
    return b2, b3


def selftest():
    ok = True
    old = git_version('0c95b85', 'libgloss/symlink.c')
    b2o, b3o = analyse(old, ['symlink.c'])
    b2n, b3n = analyse(SRC, ['symlink.c'])
    good = len(b2o) >= 1 and len(b2n) == 0
    ok = ok and good
    print('%s B2  symlink: at 0c95b85 %d flagged, now %d'
          % ('ok  ' if good else 'FAIL', len(b2o), len(b2n)))
    for f, name, ln, v, g in b2o:
        print('        would have caught: %s %s() last return %s at :%d, '
              'no-else success guards at %s' % (f, name, v, ln, g))
    for f, name, ln, v, g in b2n:
        print('        STILL flags the fixed file: %s() :%d %s' % (name, ln, g))
    print('')
    print('validation %s' % ('PASSED' if ok else 'FAILED'))
    return 0 if ok else 1


def main():
    if '--selftest' in sys.argv:
        return selftest()
    b2, b3 = analyse(SRC)
    print('=== B2: success fall-through -- a no-else success guard, and the '
          'function ends in a success return (%d) ===' % len(b2))
    for f, name, ln, v, g in b2:
        print('  %-16s %s()   last return %s at :%d   guards at %s'
              % (f, name, v, ln, g))
    print('')
    print('=== B3: a pointer function returning bare 0 (%d) ===' % len(b3))
    for f, name, rt, ln, v in b3:
        print('  %-16s %s %s()  :%d  return %s' % (f, rt, name, ln, v))
    return 0


if __name__ == '__main__':
    sys.exit(main())
