# -*- coding: utf-8 -*-
"""The two blind spots errnoaudit.py documented and could not see.

PASS A -- a failure returned as another function's CALL RESULT.
  errnoaudit.py judges "return -1" and "return NULL" but skips "return f(...)",
  so mallocglue.c was never flagged even though malloc, calloc and memalign all
  returned memamiga()'s NULL and memamiga set no errno. The allocator findings
  of 4ab95ed came from reading malloc.c, not from the tool.
  Method: map every function DEFINED in libgloss to whether its body mentions
  errno at all. A "return f(...)" whose callee never mentions errno propagates
  a failure with nothing set. A callee outside libgloss is looked up in
  SETS_OWN, and anything unknown is reported for reading rather than assumed.

PASS B -- a failure value of ZERO.
  errnoaudit.py deliberately excludes bare "return 0", because nearly every
  function here returns 0 for SUCCESS -- which left the symlink.c shape
  invisible: before bf9d78b it fell through to "return 0" on failure.
  Method: classify each function by its declared return type and the SET of
  constants it returns.
    pointer type, returns 0 or NULL  -> 0 IS a failure, errno required
    int, returns {0, -1} or {0}      -> 0 is success, skip
    int, returns {0, 1} / {0, n}     -> ambiguous, read it
  Only the first and third are reported.

Both passes are validated against answers taken from GIT HISTORY, so the known
answer is a fact and not my recollection:
  malloc.c at 7b4e20a   -- memamiga set no errno, so pass A must flag
                           mallocglue.c's three returns. Current malloc.c must
                           come out clean.
  symlink.c at 0c95b85  -- returned 0 on the __amigapath failure, so pass B
                           must flag it. Current symlink.c must come out clean.

Run:  wsl python3 -I /mnt/d/tmp/errnoaudit2.py [--selftest]
"""
import io
import os
import re
import subprocess
import sys
import tempfile

SRC = '/mnt/d/tmp/Newlib_WarpOS-git/libgloss'
REPO = '/mnt/d/tmp/Newlib_WarpOS-git'

ERRNO_ANY = re.compile(r'\berrno\s*=(?!=)|\b__seterrno\s*\(')
RET_EXPR = re.compile(r'\breturn\b([^;]*);')
CAST = re.compile(r'^\(\s*[\w \t\*]+\s*\)\s*')
CALLHEAD = re.compile(r'^([A-Za-z_]\w*)\s*\(')


def propagated_call(expr):
    """The callee name when the return expression IS exactly one call.

    "return f(a,b)"            -> 'f'
    "return (char *)f(a)"      -> 'f'
    "return f(a) ? 0 : -1"     -> None   (prot.c:58: the value is not passed on)
    "return f(a) == NULL"      -> None
    """
    e = expr.strip()
    while True:
        m = CAST.match(e)
        if not m:
            break
        e = e[m.end():].strip()
    while e.startswith('(') and e.endswith(')'):
        depth, ok = 0, True
        for i, c in enumerate(e):
            if c == '(':
                depth += 1
            elif c == ')':
                depth -= 1
                if depth == 0 and i != len(e) - 1:
                    ok = False
                    break
        if not ok:
            break
        e = e[1:-1].strip()
    m = CALLHEAD.match(e)
    if not m:
        return None
    depth = 0
    for i, c in enumerate(e):
        if c == '(':
            depth += 1
        elif c == ')':
            depth -= 1
            if depth == 0:
                # the call must end the expression: anything after it means
                # the value was compared, selected or combined, not returned
                return m.group(1) if i == len(e) - 1 else None
    return None
RET_CONST = re.compile(r'\breturn\b\s*([^;]*);')
FUNC = re.compile(r'^([A-Za-z_][\w \t\*]*?)\b([A-Za-z_]\w*)\s*\([^;{]*\)\s*$')

# Callees outside libgloss that set errno themselves.
SETS_OWN = set("""malloc calloc realloc memalign free fopen fdopen freopen
fclose fread fwrite fseek ftell setvbuf __sfp _open_fp""".split())
# Callees outside libgloss that are known NOT to set errno (AmigaOS/exec/dos
# and the PPC library): a failure propagated from one of these carries nothing.
NO_ERRNO = set("""Open Close Read Write Seek SetFileSize Examine ExNext Lock
UnLock DupLock ParentDir NameFromLock NameFromFH SetProtection SetOwner
SetComment SetFileDate DeleteFile Rename CreateDir MakeLink ReadLink
IsInteractive SetMode WaitForChar CheckSignal Input Output IoErr GetVar SetVar
DeleteVar FindTask AllocPooledPPC FreePooledPPC CreatePoolPPC DeletePoolPPC
CopyMemPPC AllocVecPPC FreeVecPPC WaitTime GetSysTimePPC SignalPPC
OpenLibrary CloseLibrary SocketBaseTagList ParsePattern MatchPattern
SystemTags DateStamp strlen strcpy strcmp memset memcpy""".split())


def strip_comments(text):
    out, i, n = [], 0, len(text)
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
    """[(rettype, name, lo, hi)] for each top-level function body."""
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
                out.append((m.group(1).strip(), m.group(2), i + 1, end + 1))
                i = end
        i += 1
    return out


def load(src=SRC, files=None):
    """{name: (file, rettype, body_text, mentions_errno)} over the tree."""
    table = {}
    names = files if files else sorted(f for f in os.listdir(src)
                                       if f.endswith('.c'))
    cache = {}
    for f in names:
        text = strip_comments(io.open(os.path.join(src, f),
                                      encoding='utf-8', errors='replace').read())
        cache[f] = text
        lines = text.split('\n')
        for rt, name, lo, hi in functions(text):
            body = '\n'.join(lines[lo - 1:hi])
            table[name] = [f, rt, body, bool(ERRNO_ANY.search(body))]

    # TRANSITIVE: a function can set errno if it does so itself or if anything
    # it calls can. Fixed point, so a chain of any length is followed --
    # creat -> open -> _open_fp, and _malloc_r -> malloc -> memamiga, are the
    # two that made the one-level version report a false gap.
    callre = re.compile(r'\b([A-Za-z_]\w*)\s*\(')
    calls = {}
    for name, (f, rt, body, direct) in table.items():
        calls[name] = set(m.group(1) for m in callre.finditer(body)
                          if m.group(1) != name)
    changed = True
    while changed:
        changed = False
        for name in table:
            if table[name][3]:
                continue
            for c in calls[name]:
                if (c in table and table[c][3]) or c in SETS_OWN:
                    table[name][3] = True
                    changed = True
                    break
    return table, cache


def pass_a(table, cache):
    """return f(...) where f propagates a failure with no errno."""
    rows = []
    for f, text in sorted(cache.items()):
        lines = text.split('\n')
        for rt, name, lo, hi in functions(text):
            for p in range(lo - 1, hi):
                m = RET_EXPR.search(lines[p])
                if not m:
                    continue
                callee = propagated_call(m.group(1))
                if not callee:
                    continue
                # A void function returns no value, so there is nothing to
                # propagate: mallocglue.c:66 is
                # "void _free_r(...) { return free(ptr); }".
                if re.match(r'^(static\s+)?void\b', rt) and '*' not in rt:
                    continue
                if callee in table:
                    if not table[callee][3]:
                        rows.append((f, name, p + 1, callee,
                                     'libgloss %s() never mentions errno'
                                     % callee))
                elif callee in SETS_OWN:
                    continue
                elif callee in NO_ERRNO:
                    rows.append((f, name, p + 1, callee,
                                 '%s() is an OS call that sets no errno'
                                 % callee))
                else:
                    rows.append((f, name, p + 1, callee,
                                 'callee %s() not classified -- read it'
                                 % callee))
    return rows


# pass_b was REMOVED. It classified functions by the SET of constants they
# return and flagged int functions returning 0 but never -1 -- which could not
# see its own known answer: symlink.c at 0c95b85 returns BOTH -1 (:28, :39) and
# 0 (:43), so the rule skipped the very bug it was written for. The working
# instrument is errnoaudit2b.py, whose B2 looks for the STRUCTURE instead: a
# no-else success-test guard in a function that ends in a success return. It
# catches symlink.c at 0c95b85 naming guards [31, 33] and is clean on the
# fixed file.


def git_version(rev, path):
    """Materialise one file at a revision into a temp dir, return the dir."""
    d = tempfile.mkdtemp()
    out = subprocess.check_output(
        ['git', '-C', REPO, 'show', '%s:%s' % (rev, path)])
    with open(os.path.join(d, os.path.basename(path)), 'wb') as fh:
        fh.write(out)
    return d


def selftest():
    ok = True

    # ---- pass A: malloc.c at 7b4e20a had a memamiga() with no errno -------
    old = git_version('7b4e20a', 'libgloss/malloc.c')
    for f in ('mallocglue.c', 'realloc.c'):
        subprocess.check_call(['cp', os.path.join(SRC, f), old])
    t_old, c_old = load(old, ['malloc.c', 'mallocglue.c', 'realloc.c'])
    a_old = [r for r in pass_a(t_old, c_old) if r[3] == 'memamiga']
    t_new, c_new = load(SRC, ['malloc.c', 'mallocglue.c', 'realloc.c'])
    a_new = [r for r in pass_a(t_new, c_new) if r[3] == 'memamiga']
    good = len(a_old) >= 2 and len(a_new) == 0
    ok = ok and good
    print('%s pass A  memamiga returns: at 7b4e20a %d flagged, now %d'
          % ('ok  ' if good else 'FAIL', len(a_old), len(a_new)))
    for r in a_old:
        print('        would have caught: %s %s() :%d return %s()'
              % (r[0], r[1], r[2], r[3]))

    # The pass B half of this selftest moved to errnoaudit2b.py
    # along with the instrument it tests.

    print('')
    print('validation %s' % ('PASSED' if ok else 'FAILED'))
    return 0 if ok else 1


def main():
    if '--selftest' in sys.argv:
        return selftest()
    table, cache = load()
    a = pass_a(table, cache)
    print('functions indexed: %d   sources: %d' % (len(table), len(cache)))
    print('')
    print('=== PASS A: a failure returned as another call result (%d) ===' % len(a))
    last = None
    for f, fn, line, callee, why in a:
        if f != last:
            print('  %s' % f)
            last = f
        print('      %s() :%d   return %s()   -- %s' % (fn, line, callee, why))
    print('')
    print('(pass B lives in errnoaudit2b.py -- B2 and B3 -- because the '
          'value-set rule here failed its own known answer.)')
    return 0


if __name__ == '__main__':
    sys.exit(main())
