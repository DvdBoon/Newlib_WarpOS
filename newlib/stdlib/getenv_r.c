/*
FUNCTION
<<_getenv_r>>---look up environment variable

INDEX
	_getenv_r
INDEX
	environ

SYNOPSIS
	#include <stdlib.h>
	char *_getenv_r(struct _reent *<[reent_ptr]>, const char *<[name]>);

DESCRIPTION
<<_getenv_r>> searches the list of environment variable names and values
(using the global pointer ``<<char **environ>>'') for a variable whose
name matches the string at <[name]>.  If a variable name matches,
<<_getenv_r>> returns a pointer to the associated value.

RETURNS
A pointer to the (string) value of the environment variable, or
<<NULL>> if there is no such environment variable.

PORTABILITY
<<_getenv_r>> is not ANSI; the rules for properly forming names of environment
variables vary from one system to another.  This implementation does not
permit '=' to be in identifiers.

<<_getenv_r>> requires a global pointer <<environ>>.
*/

/* This file may have been modified by DJ Delorie (Jan 1991).  If so,
** these modifications are Copyright (C) 1991 DJ Delorie.
*/

/*
 * Copyright (c) 1987 Regents of the University of California.
 * All rights reserved.
 *
 * Redistribution and use in source and binary forms are permitted
 * provided that: (1) source distributions retain this entire copyright
 * notice and comment, and (2) distributions including binaries display
 * the following acknowledgement:  ``This product includes software
 * developed by the University of California, Berkeley and its contributors''
 * in the documentation or other materials provided with the distribution
 * and in all advertising materials mentioning features or use of this
 * software. Neither the name of the University nor the names of its
 * contributors may be used to endorse or promote products derived
 * from this software without specific prior written permission.
 * THIS SOFTWARE IS PROVIDED ``AS IS'' AND WITHOUT ANY EXPRESS OR
 * IMPLIED WARRANTIES, INCLUDING, WITHOUT LIMITATION, THE IMPLIED
 * WARRANTIES OF MERCHANTABILITY AND FITNESS FOR A PARTICULAR PURPOSE.
 */

#include <stdlib.h>
#include <stddef.h>
#include <string.h>
#include "envlock.h"

#ifdef WARPUP
#pragma pack(push,2)
#include <dos/dos.h>
#include <dos/var.h>
#include <proto/dos.h>
#include <powerpc/powerpc_protos.h>
#include <powerpc/semaphoresPPC.h>
#pragma pack(pop)
#endif

extern char **environ;

#ifndef WARPUP
/* Only deal with a pointer to environ, to work around subtle bugs with shared
   libraries and/or small data systems where the user declares his own
   'environ'.  */
static char ***p_environ = &environ;
#endif

#ifdef WARPUP

/* One buffer per variable name ever asked for, refilled from GetVar on every
   call.  Reusing the buffer is what stops getenv() handing back heap the
   caller is forbidden to free; refilling it every call means there is no
   cached copy that could disagree with a variable the Shell changed.  The
   returned pointer stays valid until the next call for the same name.  */

struct env_value {
  struct env_value *ev_Next;
  char             *ev_Name;
  char             *ev_Value;
  size_t            ev_Size;		/* bytes allocated at ev_Value */
};

static struct env_value         *env_values;
static struct SignalSemaphorePPC env_sem;

static char *__env_value (const char *name)
{
  struct env_value *ev;
  LONG              len;

  ObtainSemaphorePPC(&env_sem);

  for (ev = env_values; ev; ev = ev->ev_Next)
    if (!strcmp(ev->ev_Name, name))
      break;

  if (!ev)
    {
      if (!(ev = malloc(sizeof *ev)))
        goto fail;
      ev->ev_Size  = 128;
      ev->ev_Value = NULL;
      if (!(ev->ev_Name = malloc(strlen(name) + 1)))
        {
          free(ev);
          goto fail;
        }
      strcpy(ev->ev_Name, name);
      if (!(ev->ev_Value = malloc(ev->ev_Size)))
        {
          free(ev->ev_Name);
          free(ev);
          goto fail;
        }
      ev->ev_Next = env_values;
      env_values  = ev;
    }

  /* GetVar writes the terminator itself and reports the characters it put in
     the buffer, so a value that fills the buffer to its last byte may have
     been truncated - grow and ask again.  Testing the buffer this way stays
     correct under both the V36 and the V37 return value, which the GetVar
     BUGS section says differ.  */
  for (;;)
    {
      len = GetVar((STRPTR)name, (STRPTR)ev->ev_Value, (LONG)ev->ev_Size,
                   GVF_BINARY_VAR);
      if (len < 0)
        goto fail;			/* not defined */
      if ((size_t)len + 1 < ev->ev_Size)
        break;
      {
        char   *bigger;
        size_t  want = ev->ev_Size << 1;

        if (want <= ev->ev_Size)	/* size_t wrapped */
          goto fail;
        if (!(bigger = realloc(ev->ev_Value, want)))
          goto fail;
        ev->ev_Value = bigger;
        ev->ev_Size  = want;
      }
    }

  ReleaseSemaphorePPC(&env_sem);
  return ev->ev_Value;

fail:
  ReleaseSemaphorePPC(&env_sem);
  return NULL;
}

/* The semaphore must exist before anything calls getenv().  __initamigapath
   does (__stdiowin.c:138) and is registered at 160; the .init list runs in
   ascending priority order, because startupwos.c:256 passes flag -1 and :175
   inverts the key for the descending walk at :167-192.  __initmalloc is 110
   and the pool allocates, so 120 sits between the two.  The .fini list runs
   descending, so 120 also frees the buffers before __exitmalloc at 110
   (malloc.c:78-79) takes the arena down.  */

void __init_env (void)
{
  InitSemaphorePPC(&env_sem);
}

void __exit_env (void)
{
  struct env_value *ev, *next;

  for (ev = env_values; ev; ev = next)
    {
      next = ev->ev_Next;
      free(ev->ev_Value);
      free(ev->ev_Name);
      free(ev);
    }
  env_values = NULL;
  FreeSemaphorePPC(&env_sem);
}

  static void *const __hunkctor_init_env[2]
  __attribute__((section(".init"), used)) = { (void *) __init_env, (void *) 120 };
  static void *const __hunkctor_fini_env[2]
  __attribute__((section(".fini"), used)) = { (void *) __exit_env, (void *) 120 };

#endif /* WARPUP */

/*
 * _findenv --
 *	Returns pointer to value associated with name, if any, else NULL.
 *	Sets offset to be the offset of the name/value combination in the
 *	environmental array, for use by setenv(3) and unsetenv(3).
 *
 *	This routine *should* be a static; don't use it.
 */

char *
_findenv_r (struct _reent *reent_ptr,
	register const char *name,
	int *offset)
{
#ifndef WARPUP  
  register int len;
  register char **p;
  const char *c;

  ENV_LOCK;

  /* In some embedded systems, this does not get set.  This protects
     newlib from dereferencing a bad pointer.  */
  if (!*p_environ)
    {
      ENV_UNLOCK;
      return NULL;
    }

  c = name;
  while (*c && *c != '=')  c++;
 
  /* Identifiers may not contain an '=', so cannot match if does */
  if(*c != '=')
    {
    len = c - name;
    for (p = *p_environ; *p; ++p)
      if (!strncmp (*p, name, len))
        if (*(c = *p + len) == '=')
	{
	  *offset = p - *p_environ;
	  ENV_UNLOCK;
	  return (char *) (++c);
	}
    }
  ENV_UNLOCK;
  return NULL;
  
#else
  (void) reent_ptr;		/* the WarpOS arm takes nothing from it */

  /* The WarpOS environment lives in DOS variables, not in environ, so there
     is no environ slot to report.  getenv.c:68-70 hands this function the
     caller's own pointer and _findenv is public (stdlib.h:100), so write a
     defined value rather than leave it untouched.  */
  if (offset)
    *offset = -1;

  /* The generic arm above walks name through *c, so a NULL name faults there;
     guard it here instead of inheriting that.  A name containing '=' can
     never match, which is the same conclusion the generic arm above reaches.  */
  if (name == NULL || *name == '\0')
    return NULL;
  {
    const char *c;

    for (c = name; *c; c++)
      if (*c == '=')
        return NULL;
  }

  return __env_value (name);

#endif 
}

/*
 * _getenv_r --
 *	Returns ptr to value associated with name, if any, else NULL.
 */

char *
_getenv_r (struct _reent *reent_ptr,
	const char *name)
{
  int offset;

  return _findenv_r (reent_ptr, name, &offset);
}
