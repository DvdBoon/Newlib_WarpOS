# -*- coding: utf-8 -*-
"""Only socketselect.c:25. The five select.c EBADF returns are NOT a defect:
select.c:124 sets errno = EBADF before all three scanning loops, which is what
the /* EBADF */ comments are pointing at."""
import io

K = '/mnt/d/tmp/Newlib_WarpOS-git/libgloss/socketselect.c'
t = io.open(K, encoding='utf-8', errors='replace').read()

OLD = '  return 5;\n}'
NEW = '''  /* WAS "return 5", which nothing explains: it entered with the base commit
     0c95b85 and was never a different value in this history, and it is the only
     bare positive constant on a failure path in libgloss (isatty.c:40's 1 is a
     success return, pathconf.c:58's 107 is NAME_MAX).
     It mattered because select.c tests "if (i < 0)" for failure and "if (i > 0)"
     for a ready count (:221-223, :313-320), so 5 was neither: with no
     bsdsocket.library it copied the UNTOUCHED tcpread/tcpwrite/tcpexcept sets
     into the caller's fd_sets via amitcp2fd() and added 5 to the returned count,
     reporting five descriptors ready that were never examined.
     0 is what the callers need -- no socket library means no sockets ready, and
     select() then reports only its file descriptors. -1 would be wrong: it would
     fail a select() on files alone on any machine without a TCP stack. */
  return 0;
}'''
n = t.count(OLD)
assert n == 1, 'expected 1 "return 5", found %d' % n
with io.open(K, 'w', encoding='utf-8', newline='') as fh:
    fh.write(t.replace(OLD, NEW))
print('socketselect.c: return 5 -> return 0, with the reasoning recorded')
print('select.c: UNCHANGED -- errno = EBADF at :124 already covers those five returns')
