#!/bin/sh
# My grep was repo-wide, not TREE-wide: Newlib_WarpOS tracks only the newlib
# files this port changed, so newlib's own stdio lives in the build tree.
set -u
S=/mnt/d/tmp/newlib-warpos-src/newlib-3.2.0/newlib/libc/stdio
echo "=== isatty callers in newlib's OWN stdio (build tree) ==="
grep -rn 'isatty' "$S" 2>/dev/null | grep -v '^\s*\*' | grep -vi 'subroutines required' | head -20
echo
echo "=== and what calls it in makebuf.c ==="
grep -n 'isatty\|__swhatbuf\|S_ISCHR\|couldbetty\|__SLBF' "$S/makebuf.c" 2>/dev/null | head -20
