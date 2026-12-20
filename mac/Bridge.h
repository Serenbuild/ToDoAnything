#include <libproc.h>
#include <stdio.h>
static inline int exchange_apps(const char *a, const char *b) {
    return renamex_np(a,b,RENAME_SWAP);
}
#include <sys/resource.h>
#include <unistd.h>
#include <malloc/malloc.h>
static inline void reclaim_pages(void) {
    malloc_zone_pressure_relief(NULL, 0);
}
char *todo_request(const char *path, const char *input);
char *todo_microsoft(const char *path, const void *bytes, size_t length, int apply);
void todo_free(char *s);
static inline unsigned long long footprint(int peak) {
    struct rusage_info_v4 usage = {0};
    if (proc_pid_rusage(getpid(), RUSAGE_INFO_V4, (rusage_info_t *)&usage)) return 0;
    return peak ? usage.ri_lifetime_max_phys_footprint : usage.ri_phys_footprint;
}
