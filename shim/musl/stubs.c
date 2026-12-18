/* Generic stubs for a Scarlet unikernel image: calls that cannot be
 * performed by direct kernel entries at all. A unikernel is one static
 * image in one address space, so fork/vfork and everything built on
 * __clone (clone returns twice) cannot exist; there is no thread
 * cancellation either. These are toolchain compatibility stubs shared by
 * every musl project, not per-application code: each fails with ENOSYS
 * the way Linux does for an unimplemented call, so callers that check the
 * result degrade instead of crashing.
 *
 * dlopen deliberately has no stub here: musl's static build already
 * provides a weak dlopen that fails with "Dynamic loading not supported"
 * (src/ldso/dlopen.c), and a second definition would clash. Symbols musl
 * already defines (fork, execve, wait4, posix_spawn, system, popen) are
 * likewise left alone: they reach scarlet_unikernel_linux_<name> if the
 * kernel has an entry, and fail at link time naming it otherwise.
 *
 * The scarlet_unikernel_linux_* stubs below are the same idea one level
 * down. musl is built whole, so a libc function the kernel has no entry
 * for (clone, execve, setitimer, setrlimit, setsid, truncate, wait4,
 * setuid/setgid/setpgid/setgroups/setpriority, sched_setaffinity,
 * rt_sigsuspend, __setxid)
 * still carries an undefined reference to its entry. Without a definition
 * the image fails to link even when the application never reaches that
 * function, which would make a whole class of programs (anything that
 * links fork or setrlimit) unbuildable. Returning -ENOSYS here makes the
 * call behave exactly as Linux does for an unimplemented syscall: musl
 * turns it into errno = ENOSYS and a -1 return, and callers that check
 * (Redis's daemonize/setrlimit/AOF paths all do) degrade instead of
 * crashing. These names are generated from the syscall tables, not
 * written per application, so they stay toolchain code.
 */
#include <errno.h>
#include <grp.h>
#include <pthread.h>
#include <unistd.h>
#include <sys/syscall.h>
#include <sys/time.h>
#include <sys/resource.h>

int pthread_cancel(pthread_t thread)
{
	(void)thread;
	return ENOSYS;
}

int __clone(int (*func)(void *), void *stack, int flags, void *arg, ...)
{
	(void)func;
	(void)stack;
	(void)flags;
	(void)arg;
	errno = ENOSYS;
	return -1;
}

/* Entries the kernel has no direct entry for (see the header comment).
 * Six long arguments match the generated wrapper in bits/scarlet_syscall.h,
 * which forwards every argument a missing entry might take. */
long scarlet_unikernel_linux_clone(long a, long b, long c, long d, long e, long f)
{
	(void)a; (void)b; (void)c; (void)d; (void)e; (void)f;
	return -ENOSYS;
}

long scarlet_unikernel_linux_execve(long a, long b, long c, long d, long e, long f)
{
	(void)a; (void)b; (void)c; (void)d; (void)e; (void)f;
	return -ENOSYS;
}

long scarlet_unikernel_linux_setitimer(long a, long b, long c, long d, long e, long f)
{
	(void)a; (void)b; (void)c; (void)d; (void)e; (void)f;
	return -ENOSYS;
}

long scarlet_unikernel_linux_setrlimit(long a, long b, long c, long d, long e, long f)
{
	(void)a; (void)b; (void)c; (void)d; (void)e; (void)f;
	return -ENOSYS;
}

long scarlet_unikernel_linux_setsid(long a, long b, long c, long d, long e, long f)
{
	(void)a; (void)b; (void)c; (void)d; (void)e; (void)f;
	return -ENOSYS;
}

long scarlet_unikernel_linux_truncate(long a, long b, long c, long d, long e, long f)
{
	(void)a; (void)b; (void)c; (void)d; (void)e; (void)f;
	return -ENOSYS;
}

long scarlet_unikernel_linux_wait4(long a, long b, long c, long d, long e, long f)
{
	(void)a; (void)b; (void)c; (void)d; (void)e; (void)f;
	return -ENOSYS;
}

/* More entries of the same kind, reached by the musl members the current
 * applications link: the setuid family (whose musl wrappers dispatch
 * through __setxid below, and whose direct syscalls other members name),
 * setgroups/setpriority (process setup in servers), sched_setaffinity
 * and rt_sigsuspend. A unikernel runs as uid 0 in one address space, so
 * these degrade to ENOSYS like the entries above, except where a request
 * changes nothing (setgroups and __setxid below). */
long scarlet_unikernel_linux_setgid(long a, long b, long c, long d, long e, long f)
{
	(void)a; (void)b; (void)c; (void)d; (void)e; (void)f;
	return -ENOSYS;
}

long scarlet_unikernel_linux_setuid(long a, long b, long c, long d, long e, long f)
{
	(void)a; (void)b; (void)c; (void)d; (void)e; (void)f;
	return -ENOSYS;
}

long scarlet_unikernel_linux_setpgid(long a, long b, long c, long d, long e, long f)
{
	(void)a; (void)b; (void)c; (void)d; (void)e; (void)f;
	return -ENOSYS;
}

/* Clearing the supplementary groups when there are none changes nothing,
 * so that succeeds, as it does for root on Linux; servers that start as
 * root (memcached's -u) do it before switching user. Any other request
 * would need the kernel entry and stays ENOSYS. */
long scarlet_unikernel_linux_setgroups(long a, long b, long c, long d, long e, long f)
{
	(void)b; (void)c; (void)d; (void)e; (void)f;
	if (a == 0 && getgroups(0, 0) == 0)
		return 0;
	return -ENOSYS;
}

long scarlet_unikernel_linux_setpriority(long a, long b, long c, long d, long e, long f)
{
	(void)a; (void)b; (void)c; (void)d; (void)e; (void)f;
	return -ENOSYS;
}

long scarlet_unikernel_linux_sched_setaffinity(long a, long b, long c, long d, long e, long f)
{
	(void)a; (void)b; (void)c; (void)d; (void)e; (void)f;
	return -ENOSYS;
}

long scarlet_unikernel_linux_rt_sigsuspend(long a, long b, long c, long d, long e, long f)
{
	(void)a; (void)b; (void)c; (void)d; (void)e; (void)f;
	return -ENOSYS;
}

/* musl's setxid.c is left out of the shim build (it needs a runtime
 * syscall number; see musl/build.sh). The setuid-family wrappers call
 * __setxid to run their syscall on every thread; without it they fail
 * to link. A request that names only the IDs the image already runs as
 * (or -1, "unchanged") changes nothing, so it succeeds as it does on
 * Linux; that is how a server started as root with `-u root` (memcached)
 * gets past its privilege drop. Any real change fails with ENOSYS, like
 * Linux for an unimplemented call. */
int __setxid(int nr, int id, int eid, int sid)
{
	int user = nr == SYS_setuid || nr == SYS_setreuid || nr == SYS_setresuid;
	unsigned real = user ? getuid() : getgid();
	unsigned effective = user ? geteuid() : getegid();
	int ids[3] = { id, eid, sid };
	/* setuid/setgid pass one ID, setre*id two, setres*id three. */
	int n = (nr == SYS_setuid || nr == SYS_setgid) ? 1
		: (nr == SYS_setreuid || nr == SYS_setregid) ? 2 : 3;

	for (int i = 0; i < n; i++) {
		if (ids[i] == -1)
			continue;
		if ((unsigned)ids[i] != real || (unsigned)ids[i] != effective) {
			errno = ENOSYS;
			return -1;
		}
	}
	return 0;
}
