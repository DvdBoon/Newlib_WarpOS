# -*- coding: utf-8 -*-
"""Close the open libgloss list: usleep(0), bsdsocket's @@@ errno, the inverted
errno in dup/dup2, and pclose discarding fclose's failure. symlink.c needed
nothing -- bf9d78b already fixed it and the note was stale."""
import io

R = '/mnt/d/tmp/Newlib_WarpOS-git/libgloss/'


def edit(name, pairs):
    p = R + name
    t = io.open(p, encoding='utf-8').read()
    for old, new in pairs:
        n = t.count(old)
        assert n == 1, '%s: expected 1 match, found %d for %r' % (
            name, n, old[:60])
        t = t.replace(old, new)
    io.open(p, 'w', encoding='utf-8', newline='').write(t)
    print('  %s written' % name)


# ------------------------------------------------------------------ usleep.c
edit('usleep.c', [
    ("#include <errno.h>\n#include <signal.h>\n",
     "#include <errno.h>\n"),
    ("""  if (usec == 0 || usec >= 1000000 )
    {
    errno = EINVAL;
    return -1;
    }

    result = WaitTime(SIGBREAKF_CTRL_C, usec );

    if (result & SIGBREAKF_CTRL_C )
      {
      raise(SIGABRT);
      errno = EINTR;
      return -1;
      }
  return 0;""",
     """  /* The spec cited above: "The useconds argument must be less than
     1,000,000.  If the value of useconds is 0, then the call has no effect."
     So >= 1000000 is EINVAL, which this already had right -- but ZERO IS A
     SUCCESSFUL NO-OP, not an error.  It used to return -1/EINVAL, and
     select.c called usleep(timeout->tv_usec) unguarded, so a select() with
     tv_usec == 0 returned 0 for its timeout while leaving errno at EINVAL.
     select.c:350 now guards that call as well, but the defect was here. */
  if (usec >= 1000000)
    {
    errno = EINVAL;
    return -1;
    }

  /* Returning rather than calling WaitTime(mask, 0): select.c:32-33 records
     that timer.device may have trouble with a zero delay, and "no effect" is
     exactly what the spec asks for. */
  if (usec == 0)
    return 0;

  result = WaitTime(SIGBREAKF_CTRL_C, usec );

  if (result & SIGBREAKF_CTRL_C )
    {
    /* This used to call raise(SIGABRT) first, which was DEAD CODE: raise()
       lives in libcwos.a, _raise_r sends a SIG_DFL signal to _kill_r, and kill
       is libgloss's own -- kill.c:20 handles ONLY SIGTERM and SIGINT, so
       anything else falls to kill.c:25 "errno = EINVAL; return -1", which the
       line below then overwrote.  Harmless as it stood, but a trap: the moment
       kill.c learns SIGABRT, a Ctrl-C inside usleep would start killing
       programs.  -1 with EINTR is what POSIX asks for and what select.c,
       sleep.c and nanosleep.c all do. */
    errno = EINTR;
    return -1;
    }
  return 0;"""),
])

# --------------------------------------------------------------- bsdsocket.c
edit('bsdsocket.c', [
    ("""  static char prgname[256];
  FILE * fp;
  errno = EACCES; /* @@@ */
  if (!SocketBase) {""",
     """  FILE * fp;

  /* This used to open with "errno = EACCES; /* @@@ */" -- the author's own
     placeholder -- cleared again at the success point below, so BOTH failure
     returns carried EACCES out: every socket call on a machine with no TCP
     stack reported "permission denied".  ENETDOWN (115, "Network interface is
     not configured") is what actually happened, and it is now set on each
     failure path instead of armed up here.  The dead "static char
     prgname[256]" went with it: nothing ever read it -- getprogname() is
     called directly below -- and it cost 256 bytes of BSS in every program
     that touches a socket. */
  if (!SocketBase) {"""),
    ("""      if (SocketBaseTagList(tags) != 0) {
        CloseLibrary(SocketBase);
        SocketBase = NULL;
        return -1;
      }
    }
    else
      return -1;
  }""",
     """      if (SocketBaseTagList(tags) != 0) {
        CloseLibrary(SocketBase);
        SocketBase = NULL;
        errno = ENETDOWN;
        return -1;
      }
    }
    else {
      errno = ENETDOWN;
      return -1;
    }
  }"""),
])

# ------------------------------------------------------------------- dup.c
edit('dup.c', [
    ("""        else
          errno = Errno();
          CloseSocket(dupsock);
      }
    }
    return -1;""",
     """        /* __sfp() failed, which is newlib out of FILE structures and sets
           ENOMEM.  This used to overwrite it with errno = Errno(), the socket
           library's unrelated last error -- the same inversion fixed in
           socket.c and accept.c (21ca34a).  The duplicate must still be
           closed or it is lost for the life of the program, and the missing
           braces made that line look like part of the else when it is reached
           only because the branch above returns. */
        CloseSocket(dupsock);
      }
      else
        /* Dup2Socket() ITSELF failed, and this is where Errno() belongs.  No
           errno was set here at all: control fell to the return below with
           whatever errno happened to hold. */
        errno = Errno();
    }
    return -1;"""),
])

# ------------------------------------------------------------------ dup2.c
edit('dup2.c', [
    ("""        else
          errno = Errno();
          CloseSocket(dupsock);
      }
    }
    return -1;""",
     """        /* Same inversion as dup.c:50 and the same fix: __sfp() failing is
           ENOMEM, not a socket error, and the duplicate still has to be
           closed. */
        CloseSocket(dupsock);
      }
      else
        /* Dup2Socket() itself failed -- Errno() belongs here, and nothing set
           it before. */
        errno = Errno();
    }
    return -1;"""),
])

# ----------------------------------------------------------------- pclose.c
edit('pclose.c', [
    ("#include <stdio.h>\n", "#include <stdio.h>\n#include <errno.h>\n"),
    ("""int pclose(FILE *fp)
{
  if (fp) {
    /* @@@ we need to wait until the process terminates, and return
       it's exit code @@@ */
    fclose(fp);
    return 0;
  }
  return -1;
}""",
     """int pclose(FILE *fp)
{
  if (fp == NULL) {
    /* It used to return -1 here with no errno at all. */
    errno = EBADF;
    return -1;
  }

  /* THE EXIT CODE STILL CANNOT BE RETURNED, and the reason is in popen.c
     rather than here: popen.c:49 launches the command with SYS_Asynch, TRUE,
     so SystemTags() returns as soon as the process starts and popen keeps
     NOTHING that identifies it -- no process pointer, no handle, no
     completion signal.  There is nothing for pclose to wait on.  Giving it
     one means changing popen() to keep a handle (CreateNewProc with
     NP_ExitCode, or a signal on exit), which is a redesign of popen and not a
     change to pclose, so it is left undone deliberately rather than marked
     @@@.  A caller that needs the exit status cannot get it from this port.

     What IS fixed: fclose()'s result was discarded, so pclose() reported
     success for a stream that failed to flush or close.  POSIX requires -1 on
     error, and fclose() has already set errno. */
  if (fclose(fp) != 0)
    return -1;

  return 0;
}"""),
])

print('all five files done')
