/*
** QEMU plugin (user mode, API 4) that counts the instructions a program runs.
** Writes the count so far to the file out=F each time the program asks for its
** CPU time, which is what os.clock() does. For machines without hardware
** counters. The declarations stand here, since distributions rarely ship
** qemu-plugin.h (docs/devel/tcg-plugins in QEMU's sources).
*/
#include <stdint.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <sys/syscall.h>
#include <time.h>

#define API __attribute__((visibility("default")))

typedef uint64_t plugin_id;
struct qemu_plugin_tb;
typedef struct { void *score; size_t offset; } counter_t;
enum { ADD_U64 };

extern size_t qemu_plugin_tb_n_insns (const struct qemu_plugin_tb *tb);
extern void *qemu_plugin_scoreboard_new (size_t size);
extern uint64_t qemu_plugin_u64_sum (counter_t c);
extern void qemu_plugin_register_vcpu_tb_trans_cb (plugin_id id,
  void (*f) (plugin_id, struct qemu_plugin_tb *));
extern void qemu_plugin_register_vcpu_tb_exec_inline_per_vcpu (
  struct qemu_plugin_tb *tb, int op, counter_t c, uint64_t n);
extern void qemu_plugin_register_vcpu_syscall_cb (plugin_id id,
  void (*f) (plugin_id, unsigned, int64_t, uint64_t, uint64_t, uint64_t,
             uint64_t, uint64_t, uint64_t, uint64_t, uint64_t));

API int qemu_plugin_version = 4;

static counter_t count;
static FILE *out;

static void translated (plugin_id id, struct qemu_plugin_tb *tb) {
  (void)id;
  qemu_plugin_register_vcpu_tb_exec_inline_per_vcpu(tb, ADD_U64, count,
                                                    qemu_plugin_tb_n_insns(tb));
}

static void called (plugin_id id, unsigned cpu, int64_t num, uint64_t a1,
                    uint64_t a2, uint64_t a3, uint64_t a4, uint64_t a5,
                    uint64_t a6, uint64_t a7, uint64_t a8) {
  (void)id; (void)cpu; (void)a2; (void)a3; (void)a4; (void)a5; (void)a6; (void)a7; (void)a8;
  if (num == SYS_clock_gettime && a1 == CLOCK_PROCESS_CPUTIME_ID) {
    fprintf(out, "%llu\n", (unsigned long long)qemu_plugin_u64_sum(count));
    fflush(out);
  }
}

API int qemu_plugin_install (plugin_id id, const void *info, int argc, char **argv) {
  (void)info;
  if (argc != 1 || strncmp(argv[0], "out=", 4) != 0 ||
      (out = fopen(argv[0] + 4, "w")) == NULL) return 1;
  count.score = qemu_plugin_scoreboard_new(sizeof(uint64_t));
  qemu_plugin_register_vcpu_tb_trans_cb(id, translated);
  qemu_plugin_register_vcpu_syscall_cb(id, called);
  return 0;
}
