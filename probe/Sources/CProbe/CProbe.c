#include "CProbe.h"
#include <malloc.h>
#include <valgrind/callgrind.h>

void probe_start(void) { CALLGRIND_START_INSTRUMENTATION; CALLGRIND_ZERO_STATS; }
void probe_stop(void) { CALLGRIND_STOP_INSTRUMENTATION; }
void probe_toggle(void) { CALLGRIND_TOGGLE_COLLECT; }
void probe_dump(const char *name) { CALLGRIND_DUMP_STATS_AT(name); }
long probe_heap(void) {
    struct mallinfo2 m = mallinfo2();
    return (long)(m.uordblks + m.hblkhd);
}
