// Spawn a command N times and report wall-clock start-to-exit times (ms).
// usage: spawnbench N cmd [args...]
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <sys/wait.h>
#include <time.h>
#include <fcntl.h>
extern char **environ;
static int cmp(const void *a, const void *b) { double x=*(double*)a, y=*(double*)b; return x<y?-1:x>y; }
int main(int argc, char **argv) {
  int n = atoi(argv[1]); double *t = malloc(sizeof(double)*n);
  posix_spawn_file_actions_t fa; posix_spawn_file_actions_init(&fa);
  posix_spawn_file_actions_addopen(&fa, 1, "/dev/null", O_WRONLY, 0);
  for (int i = -5; i < n; i++) {             // 5 warm-up runs
    struct timespec a, b; clock_gettime(CLOCK_MONOTONIC, &a);
    pid_t pid; if (posix_spawn(&pid, argv[2], &fa, NULL, argv+2, environ)) { perror("spawn"); return 1; }
    int st; waitpid(pid, &st, 0); clock_gettime(CLOCK_MONOTONIC, &b);
    if (i >= 0) t[i] = (b.tv_sec-a.tv_sec)*1e3 + (b.tv_nsec-a.tv_nsec)/1e6;
  }
  qsort(t, n, sizeof(double), cmp); double s=0; for (int i=0;i<n;i++) s+=t[i];
  printf("median %.2f ms  mean %.2f  p90 %.2f  min %.2f\n", t[n/2], s/n, t[n*9/10], t[0]);
}
