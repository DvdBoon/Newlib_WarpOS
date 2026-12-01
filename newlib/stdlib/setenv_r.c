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

/* WarpOS: getenv_r.c's live arm reads the environment with GetVar, i.e. from
   DOS variables, not from environ.  The generic bodies below write environ
   and take the slot index from _findenv_r's third argument, which that arm
   never sets - so under WARPUP the writes go through SetVar and DeleteVar
   instead and no environ slot is involved.  putenv needs no separate arm:
   _putenv_r:52 calls _setenv_r.  */

#include <reent.h>

#include <stddef.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <errno.h>
#include "envlock.h"

#ifdef WARPUP
#pragma pack(push,2)
#include <dos/dos.h>
#include <dos/var.h>
#include <proto/dos.h>
#pragma pack(pop)
#endif

#ifndef WARPUP
extern char **environ;

/* Only deal with a pointer to environ, to work around subtle bugs with shared
   libraries and/or small data systems where the user declares his own
   'environ'.  */
static char ***p_environ = &environ;

/* _findenv_r is defined in getenv_r.c.  */
extern char *_findenv_r (struct _reent *, const char *, int *);
#endif

/*
 * _setenv_r --
 *	Set the value of the environmental variable "name" to be
 *	"value".  If rewrite is set, replace any current value.
 *	If "name" contains equal sign, -1 is returned, and errno is
 *	set to EINVAL;
 */

int
_setenv_r (struct _reent *reent_ptr,
	const char *name,
	const char *value,
	int rewrite)
{
#ifdef WARPUP
  (void) reent_ptr;		/* the WarpOS arm takes nothing from it */
  char probe[1];

  /* The generic body below calls strchr(name,'=') and strlen(value) with no
     NULL check, so either one faults there; _unsetenv_r guards its name but
     this one does not.  Guard both here.  */
  if (name == NULL || name[0] == '\0' || strchr(name, '=') || value == NULL)
    {
      errno = EINVAL;
      return -1;
    }

  /* rewrite == 0 means leave an existing variable alone.  GetVar returns -1
     when the name is not defined, so >= 0 means it is; a 1-byte buffer is
     legal, only a size of 0 is rejected (GetVar RESULT).  */
  if (!rewrite && GetVar((STRPTR)name, (STRPTR)probe, 1, GVF_BINARY_VAR) >= 0)
    return 0;

  /* size -1 means "buffer contains a null-terminated string", and with
     neither GVF_LOCAL_ONLY nor GVF_GLOBAL_ONLY the default is to set a local,
     i.e. per-process, variable - which is what setenv means (SetVar INPUTS).
     LV_VAR is the only type that can be global (SetVar BUGS).  */
  if (!SetVar((STRPTR)name, (STRPTR)value, -1, LV_VAR))
    {
      errno = ENOMEM;
      return -1;
    }

  return 0;
#else
  static int alloced;		/* if allocated space before */
  register char *C;
  int l_value, offset;

  if (strchr(name, '='))
    {
      errno = EINVAL;
      return -1;
    }

  ENV_LOCK;

  l_value = strlen (value);
  if ((C = _findenv_r (reent_ptr, name, &offset)))
    {				/* find if already exists */
      if (!rewrite)
        {
          ENV_UNLOCK;
	  return 0;
        }
      if (strlen (C) >= l_value)
	{			/* old larger; copy over */
	  while ((*C++ = *value++) != 0);
          ENV_UNLOCK;
	  return 0;
	}
    }
  else
    {				/* create new slot */
      register int cnt;
      register char **P;

      for (P = *p_environ, cnt = 0; *P; ++P, ++cnt);
      if (alloced)
	{			/* just increase size */
	  *p_environ = (char **) _realloc_r (reent_ptr, (char *) environ,
					     (size_t) (sizeof (char *) * (cnt + 2)));
	  if (!*p_environ)
            {
              ENV_UNLOCK;
	      return -1;
            }
	}
      else
	{			/* get new space */
	  alloced = 1;		/* copy old entries into it */
	  P = (char **) _malloc_r (reent_ptr, (size_t) (sizeof (char *) * (cnt + 2)));
	  if (!P)
            {
              ENV_UNLOCK;
	      return (-1);
            }
	  memcpy((char *) P,(char *) *p_environ, cnt * sizeof (char *));
	  *p_environ = P;
	}
      (*p_environ)[cnt + 1] = NULL;
      offset = cnt;
    }
  for (C = (char *) name; *C && *C != '='; ++C);	/* no `=' in name */
  if (!((*p_environ)[offset] =	/* name + `=' + value */
	_malloc_r (reent_ptr, (size_t) ((int) (C - name) + l_value + 2))))
    {
      ENV_UNLOCK;
      return -1;
    }
  for (C = (*p_environ)[offset]; (*C = *name++) && *C != '='; ++C);
  for (*C++ = '='; (*C++ = *value++) != 0;);

  ENV_UNLOCK;

  return 0;
#endif
}

/*
 * _unsetenv_r(name) --
 *	Delete environmental variable "name".
 */
int
_unsetenv_r (struct _reent *reent_ptr,
        const char *name)
{
#ifdef WARPUP
  (void) reent_ptr;		/* the WarpOS arm takes nothing from it */

  /* Name cannot be NULL, empty, or contain an equal sign.  */
  if (name == NULL || name[0] == '\0' || strchr(name, '='))
    {
      errno = EINVAL;
      return -1;
    }

  /* DeleteVar returning FALSE only means the variable was not there, and
     unsetenv is defined to succeed for a name that does not exist.  The
     generic body below loops on _findenv_r until the name is gone, which
     cannot terminate against a GetVar-backed _findenv_r.  */

  /* TWO calls, not one.  DeleteVar INPUTS: "The default (control=LV_VAR) is
     to delete a local variable first, if one is found, otherwise delete a
     global variable" - i.e. one entry per call.  _setenv_r:97 always creates
     a LOCAL (SetVar's default scope), so a name that also exists globally in
     ENV: ends up in BOTH scopes, and a single default call would remove only
     the local.  getenv reads local then global (GetVar INPUTS), so it would
     then return the OLD GLOBAL VALUE after an unsetenv that reported success.
     The scope flags are mutually exclusive, so clearing both needs two calls.

     GVF_SAVE_VAR is deliberately NOT passed: setenv never writes ENVARC:, so
     unsetenv must not delete from it either - that would destroy a saved
     variable the process never created.  Deleting the ENV: global is already
     this port's behaviour for a name with no local (measured 1 Dec 2026), so
     this only makes that behaviour consistent when a local exists too.  */
  DeleteVar((STRPTR)name, LV_VAR | GVF_LOCAL_ONLY);
  DeleteVar((STRPTR)name, LV_VAR | GVF_GLOBAL_ONLY);

  return 0;
#else
  register char **P;
  int offset;

  /* Name cannot be NULL, empty, or contain an equal sign.  */
  if (name == NULL || name[0] == '\0' || strchr(name, '='))
    {
      errno = EINVAL;
      return -1;
    }

  ENV_LOCK;

  while (_findenv_r (reent_ptr, name, &offset))	/* if set multiple times */
    { 
      for (P = &(*p_environ)[offset];; ++P)
        if (!(*P = *(P + 1)))
	  break;
    }

  ENV_UNLOCK;
  return 0;
#endif
}
