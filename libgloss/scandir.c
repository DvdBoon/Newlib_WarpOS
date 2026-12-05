/*
 * scandir() and alphasort() for the WarpOS port.
 *
 * Written for this port rather than taken from newlib's
 * newlib/libc/posix/scandir.c, which cannot be built here: it includes
 * <sys/cdefs.h> (:34) and <sys/lock.h> (:49), neither of which exists under
 * /gg/ppc-warpos/include, and calls reallocarray() (:115), which is defined in
 * an installed archive but declared in no installed header.  The whole of that
 * file is also inside #ifndef HAVE_OPENDIR, as are the other eight files in
 * obj-libc/posixsrc, because this port supplies libgloss/dir.c instead.
 *
 * This uses only what the port has: opendir/readdir/closedir from dir.c,
 * malloc/realloc/free, qsort and strcoll.
 *
 * POSIX 2008 signatures.  dirent.h used to declare both comparators as
 * (const void *, const void *) -- the older BSD form -- which disagreed with
 * newlib's own implementation and could not compile beside it, since that file
 * includes <dirent.h>.  The header now matches these definitions.
 */

#include <dirent.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include <stddef.h>

int scandir(const char *dirname, struct dirent ***namelist,
            int (*sel)(const struct dirent *),
            int (*dcomp)(const struct dirent **, const struct dirent **))
{
	DIR *dirp;
	struct dirent **names = NULL, **grown;
	struct dirent *d, *copy;
	size_t cnt = 0, max = 0, len, sz;

	if ((dirname == NULL) || (namelist == NULL)) {
		errno = EINVAL;
		return -1;
	}

	if ((dirp = opendir(dirname)) == NULL)
		return -1;			/* opendir set errno */

	while ((d = readdir(dirp)) != NULL) {
		if ((sel != NULL) && !sel(d))
			continue;

		if (cnt == max) {
			size_t nmax = (max != 0) ? (max * 2) : 32;
			grown = (struct dirent **)realloc(names,
			                                  nmax * sizeof(*names));
			if (grown == NULL)
				goto fail;
			names = grown;
			max = nmax;
		}

		/* strlen rather than d_namlen: dir.c:137 sets d_namlen from
		   strlen() of the same string, so they agree, but this does not
		   depend on that field being right.  d_namlen is a u_int8_t,
		   which would also truncate a name over 255 -- AmigaOS
		   fib_FileName is 108 bytes so that cannot happen today. */
		len = strlen(d->d_name);
		sz = offsetof(struct dirent, d_name) + len + 1;

		if ((copy = (struct dirent *)malloc(sz)) == NULL)
			goto fail;		/* malloc set ENOMEM */

		memcpy(copy, d, offsetof(struct dirent, d_name));
		memcpy(copy->d_name, d->d_name, len);
		copy->d_name[len] = '\0';

		names[cnt++] = copy;
	}

	closedir(dirp);

	if ((cnt != 0) && (dcomp != NULL))
		qsort(names, cnt, sizeof(*names),
		      (int (*)(const void *, const void *))dcomp);

	*namelist = names;
	return (int)cnt;

fail:
	while (cnt > 0)
		free(names[--cnt]);
	free(names);
	closedir(dirp);
	return -1;
}

int alphasort(const struct dirent **a, const struct dirent **b)
{
	/* POSIX 2008 requires strcoll(), not strcmp(). */
	return strcoll((*a)->d_name, (*b)->d_name);
}
