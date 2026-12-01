# -*- coding: utf-8 -*-
"""Per-PATH errno/return-value audit of libgloss/warpos.

WHY NOT A PER-FILE COUNT. The population that found findings 14-24 asked "does
this file ever set errno?". That instrument is WRONG and I proved it wrong:
select.c has 9 failure returns against 4 errno assignments and is CORRECT,
because :124 sets errno = EBADF before all three scanning loops and five bare
"return -1" inherit it. Arm-then-return-many is idiomatic here.

THE DOMINATOR. Each `{` gets a unique id; every event carries the stack of open
block ids. An arming event dominates a return when its stack is a PREFIX of (or
equal to) the return's stack and it came earlier in the file. That makes both
real shapes come out clean:
  select.c   errno at the function's own block, returns nested three deeper
  usleep.c   errno and return inside the SAME if-block
and still flags an errno in a sibling branch, whose stack diverges.

THREE BUCKETS, because the third is weaker evidence than the second:
  HARD      nothing arms errno on any dominating path
  VIA-CALL  the only arming is an earlier call to a function that sets errno
            itself (fclose, close, open...). Correct when that call's failure
            is what is being reported, WRONG when its failure was ignored and
            the later return is unrelated. These must be read, not trusted.
  CLEAN     an explicit errno = / __seterrno() dominates the return.

WHAT IT CANNOT DO, so no one trusts it further than it goes:
  - textual, not a real CFG: no loops, no gotos, no early-exit analysis.
    GAPS are places to READ. CLEAN IS NOT A PROOF.
  - bare `return 0` is NOT treated as a failure value, because nearly every
    function here returns 0 for success. The cost: a function whose failure
    value IS 0 -- symlink.c:43 was exactly that bug -- is invisible to this
    instrument, as is any failure returned through a variable, such as
    popen.c:72's "return fp" with fp still 0. Those need a different pass.
  - it does not know what POSIX requires each function to return. That is the
    second half of this audit and is done by reading the spec per candidate.

Run:  wsl python3 -I /mnt/d/tmp/errnoaudit.py [--via] [--csv]
"""
import io
import os
import re
import sys

SRC = '/mnt/d/tmp/Newlib_WarpOS-git/libgloss'

FAIL_VAL = re.compile(r'^\s*(-\s*1L?|NULL|\(\s*\w+\s*\*\s*\)\s*(NULL|0)|'
                      r'EOF|\(\s*(clock_t|time_t|off_t|pid_t)\s*\)\s*'
                      r'-\s*1L?)\s*$')

ERRNO_SET = re.compile(r'\berrno\s*=(?!=)')
SETERRNO = re.compile(r'\b__seterrno\s*\(')
RETURN = re.compile(r'\breturn\b([^;]*);')

# Functions that set errno themselves. A call to one of these arms errno for
# anything after it on the same path -- weaker evidence, bucket VIA-CALL.
SETS_OWN = ('close', 'open', 'read', 'write', 'lseek', 'chmod', 'stat',
            'fstat', 'unlink', 'rmdir', 'mkdir', 'rename', 'access',
            'fcntl', 'dup', 'dup2', 'execve', 'ioctl', 'utime', 'utimes',
            'truncate', 'ftruncate', 'select', 'nanosleep', 'usleep',
            'getcwd', 'chdir', 'link', 'symlink', 'readlink', 'chown',
            'fclose', 'fopen', 'fdopen', 'freopen', 'malloc', 'realloc',
            'calloc', '_open_fp', '__socket2fd', '__init_bsdsocket',
            '__amigapath', '__sfp', 'getfd', 'Errno')
CALL_SETS = re.compile(r'\b(%s)\s*\(' % '|'.join(SETS_OWN))

FUNC = re.compile(r'^[A-Za-z_][\w \t\*]*?\b([A-Za-z_]\w*)\s*\([^;{]*\)\s*$')


def strip_comments(text):
    """Blank comments and string literals, keeping line structure."""
    out = []
    i, n = 0, len(text)
    while i < n:
        c = text[i]
        if c == '/' and i + 1 < n and text[i + 1] == '*':
            j = text.find('*/', i + 2)
            j = n if j < 0 else j + 2
            out.append(''.join('\n' if ch == '\n' else ' ' for ch in text[i:j]))
            i = j
        elif c == '/' and i + 1 < n and text[i + 1] == '/':
            j = text.find('\n', i)
            j = n if j < 0 else j
            out.append(' ' * (j - i))
            i = j
        elif c in '"\'':
            q, j = c, i + 1
            while j < n and text[j] != q:
                if text[j] == '\\':
                    j += 1
                j += 1
            out.append(' ' * (min(j + 1, n) - i))
            i = min(j + 1, n)
        else:
            out.append(c)
            i += 1
    return ''.join(out)


def functions(text):
    lines = text.split('\n')
    out, i = [], 0
    while i < len(lines):
        m = FUNC.match(lines[i].rstrip())
        if m:
            k = i
            if not lines[k].rstrip().endswith('{'):
                if k + 1 < len(lines) and lines[k + 1].strip() == '{':
                    k += 1
                else:
                    i += 1
                    continue
            depth, end = 0, None
            for p in range(k, len(lines)):
                depth += lines[p].count('{') - lines[p].count('}')
                if depth <= 0:
                    end = p
                    break
            if end is not None and end > k:
                out.append((m.group(1), i + 1, end + 1))
                i = end
        i += 1
    return out


def audit(path):
    """[(func, line, value, bucket, detail)] for every failure return."""
    text = strip_comments(io.open(path, encoding='utf-8',
                                  errors='replace').read())
    lines = text.split('\n')
    rows = []
    for name, lo, hi in functions(text):
        stack = []          # ids of the blocks currently open
        nextid = [0]
        armed = []          # (stack_tuple, line, kind) kind in 'E','S','C'
        for p in range(lo - 1, hi):
            line = lines[p]
            # events are recorded with the stack as it is BEFORE this line's
            # braces take effect, except that a '{' on this line opens a block
            # the rest of the line already belongs to.
            pre = tuple(stack)

            if ERRNO_SET.search(line):
                armed.append((pre, p + 1, 'E'))
            if SETERRNO.search(line):
                armed.append((pre, p + 1, 'S'))

            m = RETURN.search(line)
            if m:
                val = m.group(1).strip()
                if FAIL_VAL.match(val):
                    dom = [a for a in armed
                           if pre[:len(a[0])] == a[0]]
                    explicit = [a for a in dom if a[2] in ('E', 'S')]
                    viacall = [a for a in dom if a[2] == 'C']
                    if explicit:
                        pass                        # CLEAN
                    elif viacall:
                        rows.append((name, p + 1, val, 'VIA-CALL',
                                     'only armed by the call at :%d'
                                     % viacall[-1][1]))
                    else:
                        rows.append((name, p + 1, val, 'HARD',
                                     'nothing arms errno on this path'))
                # a `return f(...)` to an errno-setting function is fine and
                # needs no arming of its own; it is not a gap either way.

            # a call to an errno-setting function arms the rest of this path,
            # but only if it is not itself the return we just judged
            if CALL_SETS.search(line) and not RETURN.search(line):
                armed.append((pre, p + 1, 'C'))

            for ch in line:
                if ch == '{':
                    nextid[0] += 1
                    stack.append(nextid[0])
                elif ch == '}':
                    if stack:
                        stack.pop()
                    # leaving a block retires the arms made inside it
                    armed = [a for a in armed
                             if len(a[0]) <= len(stack)]
    return rows


def main():
    show_via = '--via' in sys.argv
    as_csv = '--csv' in sys.argv
    names = sorted(f for f in os.listdir(SRC) if f.endswith('.c'))
    hard, via = [], []
    for f in names:
        for r in audit(os.path.join(SRC, f)):
            (hard if r[3] == 'HARD' else via).append((f,) + r)

    if as_csv:
        for row in hard + via:
            print('%s,%s,%d,%s,%s' % (row[0], row[1], row[2], row[3], row[4]))
        return 0

    print('sources scanned: %d' % len(names))
    print('HARD     (nothing arms errno on that path): %d in %d files'
          % (len(hard), len(set(r[0] for r in hard))))
    print('VIA-CALL (armed only by an earlier errno-setting call): %d in %d files'
          % (len(via), len(set(r[0] for r in via))))
    print('')
    print('=== HARD -- read these first ===')
    last = None
    for f, fn, line, val, bucket, detail in hard:
        if f != last:
            print('  %s' % f)
            last = f
        print('      %s() :%d   return %s' % (fn, line, val))
    if show_via:
        print('')
        print('=== VIA-CALL -- correct when that call is what failed ===')
        last = None
        for f, fn, line, val, bucket, detail in via:
            if f != last:
                print('  %s' % f)
                last = f
            print('      %s() :%d   return %s   %s' % (fn, line, val, detail))
    return 0


if __name__ == '__main__':
    sys.exit(main())
