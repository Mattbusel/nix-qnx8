#include <stdio.h>
#include <string.h>
#include <errno.h>
#include <poll.h>
#include <unistd.h>
#include <stddef.h>
#include <sys/socket.h>
#include <sys/un.h>
#include <sys/stat.h>
int main(void) {
  int p[2]; pipe(p); write(p[1], ".", 1);
  struct pollfd f = { .fd = p[0], .events = POLLIN };
  int n = poll(&f, 1, 100);
  printf("poll=%d revents=0x%x POLLIN=0x%x POLLRDNORM=0x%x POLLRDBAND=0x%x (revents&POLLIN)=%d all-bits=%d\n",
         n, f.revents, POLLIN, POLLRDNORM, POLLRDBAND, (f.revents & POLLIN) != 0, (f.revents & POLLIN) == POLLIN);
  char lnk[256] = {0}; ssize_t l = readlink("/tmp", lnk, sizeof lnk - 1); printf("readlink(/tmp)=%s (%zd)\n", l > 0 ? lnk : strerror(errno), l);
  mkdir("/tmp/p2", 0755); unlink("/tmp/p2/sock");
  int s = socket(AF_UNIX, SOCK_STREAM, 0);
  struct sockaddr_un a; memset(&a, 0, sizeof a); a.sun_family = AF_UNIX; strcpy(a.sun_path, "/tmp/p2/sock");
  a.sun_len = offsetof(struct sockaddr_un, sun_path) + strlen(a.sun_path);
  printf("bind=%d\n", bind(s, (struct sockaddr *)&a, a.sun_len));
  struct sockaddr_un b; socklen_t bl = sizeof b; memset(&b, 0, sizeof b);
  printf("getsockname=%d len=%u sun_len=%u path=%s\n", getsockname(s, (struct sockaddr *)&b, &bl), bl, b.sun_len, b.sun_path);
  close(s); unlink("/tmp/p2/sock"); rmdir("/tmp/p2");
  return 0;
}
