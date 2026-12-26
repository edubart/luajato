/*
** Preloaded into a benchmark process by experiment.sh. The worker stays the
** same: it reads os.clock() around every batch, and this file decides what
** happens there.
**
**   BENCH_SEED=N   time() returns N. Lua's hash seed is made of the time and a
**                  stack address, so with address randomization off a run
**                  repeats, and both builds of a pair get the same seed.
**   BENCH_COUNT=F  clock() marks a border: with hardware counters it notes the
**                  user instructions so far, and they are written to F at the
**                  end. 'qemu' as F only makes the system call that count.c
**                  looks for. Without BENCH_COUNT, clock() is corrected for the
**                  CPU's frequency: a chain of multiplications of known length
**                  is timed at every border, and the time since the last one is
**                  scaled to a CPU on which the chain takes CHAIN_NS.
*/
#define _GNU_SOURCE
#include <errno.h>
#include <linux/perf_event.h>
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/syscall.h>
#include <time.h>
#include <unistd.h>

#define CHAIN 10000       /* dependent multiplications, 3 cycles each */
#define CHAIN_NS 7500.0   /* what they take at 4 GHz */

time_t time (time_t *t) {
  static time_t seed;
  if (seed == 0) {
    const char *s = getenv("BENCH_SEED");
    seed = s ? (time_t)atol(s) : 1;
  }
  if (t) *t = seed;
  return seed;
}

static double now (void) {
  struct timespec t;
  clock_gettime(CLOCK_PROCESS_CPUTIME_ID, &t);
  return (double)t.tv_sec * 1e9 + (double)t.tv_nsec;
}

static double chain (void) {  /* the best of four, so that an interrupt does not count */
  double best = 1e18;
  int k;
  for (k = 0; k < 4; k++) {
    double t = now();
    uint64_t x = 1;
    int i;
    for (i = 0; i < CHAIN; i++) {
      x *= 0x9E3779B97F4A7C15u;
      __asm__ volatile ("" : "+r"(x));
    }
    t = now() - t;
    if (t < best) best = t;
  }
  return best;
}

static clock_t corrected (void) {
  static double elapsed, last, rate;  /* corrected time, real time, chain */
  double t = now(), r = chain();
  if (rate > 0) elapsed += (t - last) * CHAIN_NS / ((r + rate) / 2);
  rate = r;
  last = now();
  return (clock_t)(elapsed / 1e3);
}


/* counting */

static const char *countfile;
static int counter = -1;
static uint64_t marks[1 << 14];
static int nmarks;

static int opencounter (void) {
  struct perf_event_attr a;
  unsigned long pmu = 0;
  FILE *f = fopen("/sys/bus/event_source/devices/cpu_core/type", "r");
  if (f != NULL) {  /* hybrid CPU: the counters of its fast cores */
    if (fscanf(f, "%lu", &pmu) != 1) pmu = 0;
    fclose(f);
  }
  memset(&a, 0, sizeof(a));
  a.size = sizeof(a);
  a.type = PERF_TYPE_HARDWARE;
  a.config = PERF_COUNT_HW_INSTRUCTIONS | ((uint64_t)pmu << 32);
  if (getenv("BENCH_FAKE_COUNTER")) {  /* to test this file without hardware counters */
    a.type = PERF_TYPE_SOFTWARE;
    a.config = PERF_COUNT_SW_TASK_CLOCK;
  }
  else a.exclude_kernel = a.exclude_hv = 1;
  return (int)syscall(SYS_perf_event_open, &a, 0, -1, -1, 0);
}

static clock_t mark (void) {
  if (counter >= 0 && nmarks < (int)(sizeof(marks) / sizeof(marks[0])) &&
      read(counter, &marks[nmarks], sizeof(marks[0])) == (ssize_t)sizeof(marks[0]))
    nmarks++;
  return (clock_t)(now() / 1e3);
}

static __attribute__((constructor)) void start (void) {
  countfile = getenv("BENCH_COUNT");
  if (countfile == NULL || strcmp(countfile, "qemu") == 0) return;
  counter = opencounter();
  if (counter < 0) {
    fprintf(stderr, "no instruction counter: %s\n", strerror(errno));
    _exit(3);
  }
}

static __attribute__((destructor)) void finish (void) {
  FILE *f;
  int i;
  if (counter < 0 || (f = fopen(countfile, "w")) == NULL) return;
  for (i = 0; i < nmarks; i++) fprintf(f, "%llu\n", (unsigned long long)marks[i]);
  fclose(f);
}

clock_t clock (void) {
  return countfile ? mark() : corrected();
}
