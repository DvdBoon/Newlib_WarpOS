#include <stdlib.h>
#include <stdio.h>
#include <string.h>
#include <errno.h>
#include <sys/syslimits.h>

#pragma pack(push,2)
#include <dos/dos.h>
#include <proto/dos.h>
#pragma pack(pop)

#include "amigapath.h"
extern void __seterrno(void);


int truncate(const char *path, off_t length)
{
	int retval;
	const char *dos_name;
	BPTR fh;

	if (path == NULL)
	{
		errno = EFAULT;
		return -1;
	}

	if (strlen(path) >= PATH_MAX)
	{
		errno = ENAMETOOLONG;
		return -1;
	}
	dos_name = __amigapath(path);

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
