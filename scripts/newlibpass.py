# -*- coding: utf-8 -*-
"""Run the three instruments built for libgloss over the NEWLIB files.

They have never been run there: errnoaudit.py:44 and errnoaudit2.py:42 both
hard-code SRC to .../libgloss, and errnoaudit2b.py imports it from the second.
The newlib audit's method was different -- every WARPUP site read plus
-Wall -Wextra -- so these three properties are unexamined for newlib:

  the per-path errno dominator  (a failure return with no errno on its path)
  pass A                        (a failure returned as another call's result)
  pass B2 / B3                  (success fall-through; a pointer returning 0)

newlib's sources sit in subdirectories, not flat like libgloss, so the files
are collected by walking instead of os.listdir.
"""
import io
import os
import sys

sys.path.insert(0, '/mnt/d/tmp')
import errnoaudit as A1
import errnoaudit2 as A2
import errnoaudit2b as A2B

ROOT = '/mnt/d/tmp/Newlib_WarpOS-git/newlib'

files = []
for d, _subdirs, names in os.walk(ROOT):
    for n in sorted(names):
        if n.endswith('.c'):
            files.append(os.path.join(d, n))

print('newlib .c files found: %d' % len(files))
for f in files:
    print('  %s' % f.replace(ROOT + '/', ''))

print('')
print('=== 1. per-path errno dominator ===')
hard = via = 0
for f in files:
    rows = A1.audit(f)
    h = [r for r in rows if r[3] == 'HARD']
    v = [r for r in rows if r[3] == 'VIA-CALL']
    hard += len(h)
    via += len(v)
    if h or v:
        print('  %s' % f.replace(ROOT + '/', ''))
        for fn, line, val, bucket, detail in h + v:
            print('      %-8s %s() :%d return %s   %s'
                  % (bucket, fn, line, val, detail))
print('  totals: HARD %d, VIA-CALL %d' % (hard, via))

print('')
print('=== 2. pass A: a failure returned as another call result ===')
# load() takes a dir + file list, so group by directory
bydir = {}
for f in files:
    bydir.setdefault(os.path.dirname(f), []).append(os.path.basename(f))
total_a = 0
for d, names in sorted(bydir.items()):
    table, cache = A2.load(d, names)
    rows = A2.pass_a(table, cache)
    total_a += len(rows)
    for fl, fn, line, callee, why in rows:
        print('  %-14s %s() :%d  return %s()   -- %s'
              % (fl, fn, line, callee, why))
print('  total: %d' % total_a)

print('')
print('=== 3. pass B2 / B3 ===')
tb2 = tb3 = 0
for d, names in sorted(bydir.items()):
    b2, b3 = A2B.analyse(d, names)
    tb2 += len(b2)
    tb3 += len(b3)
    for fl, name, ln, v, g in b2:
        print('  B2 %-14s %s() last return %s at :%d, no-else guards %s'
              % (fl, name, v, ln, g))
    for fl, name, rt, ln, v in b3:
        print('  B3 %-14s %s %s() :%d return %s' % (fl, rt, name, ln, v))
print('  totals: B2 %d, B3 %d' % (tb2, tb3))
