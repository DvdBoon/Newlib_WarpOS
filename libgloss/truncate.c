#include <stdlib.h>
#include <stdio.h>
#include <string.h>
#include <errno.h>
#include <sys/syslimits.h>

#pragma pack(push,2)
#include <dos/dos.h>
#include <proto/dos.h>
#pragma pack(pop)

extern char *__amigapath(const char *path);
extern void __seterrno(void);


int truncate(const char *path, off_t length)
{
	int retval;
	const char *converted;
	char dos_name[PATH_MAX];
	BPTR fh;

	if (path == NULL)
	{
		errno = EFAULT;
		return -1;
	}

	/* This passed the POSIX path straight to Open().  Every other path-taking
	   entry point converts first -- chmod.c:24, rename.c:34, mkdir.c:43,
	   access.c:26 -- so with NOIXPATHS=1 (__stdiowin.c:137-140) this one was
	   opening an unconverted name.  Copied out of the static buffer, because
	   __amigapath() frees it on its next call (__stdiowin.c:42-52). */
	if ((converted = __amigapath(path)) == NULL)
		return -1;		/* __amigapath() has set errno */

	if (strlen(converted) >= PATH_MAX)
	{
		errno = ENAMETOOLONG;
		return -1;
	}
	strcpy(dos_name, converted);

	if ((fh = Open((CONST_STRPTR)dos_name, MODE_OLDFILE)) != 0)
	{
		retval = (SetFileSize(fh, length, OFFSET_BEGINNING) >= 0) ? 0 : -1;
		if (retval < 0)
			__seterrno();	/* was returning -1 with errno untouched */
		Close(fh);
	}

	else
	{
		/* was unconditionally ENOENT, whatever DOS actually said */
		__seterrno();
		retval = -1;
	}

	return retval;
}
