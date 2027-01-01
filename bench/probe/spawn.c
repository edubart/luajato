/*
** spawn RUNS < JOBS: runs each job RUNS times, as a process of its own whose
** output is dropped, in turn and every second time backwards.  Prints for each run
** the job's number, its time from start to end in microseconds, and its status.
** A job is the number of its words and the words, each ended by a zero byte.
*/
#define _GNU_SOURCE
#include <fcntl.h>
#include <spawn.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/wait.h>
#include <time.h>

extern char **environ;

static double now (void) {
  struct timespec t;
  clock_gettime(CLOCK_MONOTONIC, &t);
  return (double)t.tv_sec * 1e6 + (double)t.tv_nsec * 1e-3;
}

int main (int argc, char **argv) {
  int runs = argc > 1 ? atoi(argv[1]) : 1, n = 0, r, k;
  char *word = NULL, ***jobs = NULL;
  size_t room = 0;
  posix_spawn_file_actions_t out;
  while (getdelim(&word, &room, 0, stdin) > 0) {
    int i, words = atoi(word);
    jobs = realloc(jobs, (size_t)(n + 1) * sizeof *jobs);
    jobs[n] = calloc((size_t)words + 1, sizeof **jobs);
    for (i = 0; i < words && getdelim(&word, &room, 0, stdin) > 0; i++)
      jobs[n][i] = strdup(word);
    n++;
  }
  posix_spawn_file_actions_init(&out);
  posix_spawn_file_actions_addopen(&out, 1, "/dev/null", O_WRONLY, 0);
  for (r = 0; r < runs; r++)
    for (k = 0; k < n; k++) {
      int j = r % 2 ? n - 1 - k : k, status;
      pid_t p;
      double t = now();
      if (posix_spawn(&p, jobs[j][0], &out, NULL, jobs[j], environ) != 0 ||
          waitpid(p, &status, 0) != p) {
        perror(jobs[j][0]);
        return 1;
      }
      printf("%d\t%.1f\t%d\n", j + 1, now() - t, status);
    }
  return 0;
}
