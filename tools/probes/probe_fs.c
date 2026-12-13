#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <errno.h>
#include <fcntl.h>
#include <unistd.h>
#include <pwd.h>
#include <sys/stat.h>
#include <sys/statvfs.h>
static void r(const char *what, int rc) { printf("  %-44s rc=%d %s\n", what, rc, rc < 0 ? strerror(errno) : ""); }
int main(int argc, char **argv) {
  char cwd[512]; getcwd(cwd, sizeof cwd);
  for (int i = 1; i < argc; i++) {
    char d[512], p[600]; snprintf(d, sizeof d, "%s/probe_d", argv[i]);
    struct statvfs sv; int s = statvfs(argv[i], &sv);
    printf("== %s (statvfs rc=%d fstype=%s)\n", argv[i], s, s == 0 ? sv.f_basetype : "?");
    r("mkdir", mkdir(d, 0755));
    int fd = open(d, O_RDONLY); r("open(dir, O_RDONLY)", fd);
    struct stat st; r("fstat", fstat(fd, &st)); printf("  S_ISDIR(fstat)=%d\n", S_ISDIR(st.st_mode));
    r("fchdir(fd)", fchdir(fd)); chdir(cwd);
    int f = openat(fd, "f", O_CREAT | O_WRONLY, 0644); r("openat(fd,f,O_CREAT)", f); if (f >= 0) close(f);
    r("mkdirat(fd,sub)", mkdirat(fd, "sub", 0755));
    r("faccessat(fd,nope)", faccessat(fd, "nope", F_OK, 0));
    r("unlinkat(fd,f,0)", unlinkat(fd, "f", 0));
    r("unlinkat(fd,sub,0) [want EISDIR/EPERM]", unlinkat(fd, "sub", 0));
    r("unlinkat(fd,sub,AT_REMOVEDIR)", unlinkat(fd, "sub", AT_REMOVEDIR));
    int fd2 = open(d, O_RDONLY | O_DIRECTORY); r("open(dir, O_RDONLY|O_DIRECTORY)", fd2);
    r("fchdir(fd2)", fchdir(fd2)); chdir(cwd);
    f = openat(fd2, "g", O_CREAT | O_WRONLY, 0644); r("openat(fd2,g,O_CREAT)", f); if (f >= 0) close(f);
    snprintf(p, sizeof p, "%s/g", d); unlink(p);
    close(fd); close(fd2); r("rmdir", rmdir(d));
  }
  errno = 0; long pm = pathconf("/", _PC_PATH_MAX); printf("pathconf(/,PATH_MAX)=%ld %s\n", pm, errno ? strerror(errno) : "");
  errno = 0; pm = pathconf("/tmp", _PC_PATH_MAX); printf("pathconf(/tmp,PATH_MAX)=%ld %s\n", pm, errno ? strerror(errno) : "");
  unsigned a = alarm(60); unsigned b = alarm(0); printf("alarm(60)=%u then alarm(0)=%u\n", a, b);
  struct passwd *pw = getpwnam("nobody"); printf("getpwnam(nobody)=%s\n", pw ? "found" : "NULL");
  return 0;
}
