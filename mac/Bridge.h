#include <libproc.h>
#include <sys/resource.h>
#include <unistd.h>
char *todo_request(const char *path, const char *input);
void todo_free(char *s);
static inline unsigned long long footprint(int peak) {
    struct rusage_info_v4 usage = {0};
    if (proc_pid_rusage(getpid(), RUSAGE_INFO_V4, (rusage_info_t *)&usage)) return 0;
    return peak ? usage.ri_lifetime_max_phys_footprint : usage.ri_phys_footprint;
}
