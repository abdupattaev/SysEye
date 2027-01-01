#include "Metrics.h"
#include <mach/mach.h>
#include <mach/mach_time.h>
#include <sys/sysctl.h>
#include <sys/resource.h>
#include <libproc.h>
#include <unistd.h>
#include <ifaddrs.h>
#include <net/if.h>
#include <net/route.h>
#include <string.h>
#include <stdlib.h>

int lsCores(LSTicks *out, int capacity) {
    natural_t count;
    processor_info_array_t info;
    mach_msg_type_number_t size;
    host_t host = mach_host_self();
    kern_return_t result = host_processor_info(host, PROCESSOR_CPU_LOAD_INFO, &count, &info, &size);
    mach_port_deallocate(mach_task_self(), host);
    if (result != KERN_SUCCESS) return 0;
    int n = count > capacity ? capacity : count;
    processor_cpu_load_info_t loads = (processor_cpu_load_info_t)info;
    for (int i=0; i<n; i++) {
        natural_t *t = loads[i].cpu_ticks;
        out[i] = (LSTicks){t[CPU_STATE_USER]+t[CPU_STATE_SYSTEM]+t[CPU_STATE_NICE], t[CPU_STATE_IDLE]};
    }
    vm_deallocate(mach_task_self(), (vm_address_t)info, size * sizeof(integer_t));
    return n;
}

LSHost lsHost(void) {
    LSHost s = {0};
    size_t len = sizeof(s.total);
    sysctlbyname("hw.memsize", &s.total, &len, NULL, 0);
    vm_statistics64_data_t vm;
    mach_msg_type_number_t size = HOST_VM_INFO64_COUNT;
    host_t host = mach_host_self();
    if (host_statistics64(host, HOST_VM_INFO64, (host_info64_t)&vm, &size) == KERN_SUCCESS) {
        s.wired = vm.wire_count * (uint64_t)vm_kernel_page_size;
        s.compressed = vm.compressor_page_count * (uint64_t)vm_kernel_page_size;
        uint64_t app = vm.internal_page_count > vm.purgeable_count ? vm.internal_page_count - vm.purgeable_count : 0;
        s.used = app * vm_kernel_page_size + s.wired + s.compressed;
    }
    mach_port_deallocate(mach_task_self(), host);
    struct xsw_usage swap;
    len = sizeof(swap);
    if (!sysctlbyname("vm.swapusage", &swap, &len, NULL, 0)) {
        s.swap = swap.xsu_used;
        s.swapTotal = swap.xsu_total;
        s.hasSwap = 1;
    }
    int mib[] = {CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0};
    if (!sysctl(mib, 6, NULL, &len, NULL, 0) && len > 0) {
        char *buffer = malloc(len);
        if (buffer && !sysctl(mib, 6, buffer, &len, NULL, 0)) {
            for (size_t off=0; off+sizeof(struct rt_msghdr) <= len;) {
                struct if_msghdr2 *msg = (struct if_msghdr2 *)(buffer+off);
                if (!msg->ifm_msglen || off+msg->ifm_msglen > len) break;
                off += msg->ifm_msglen;
                if (msg->ifm_type != RTM_IFINFO2 || msg->ifm_msglen < sizeof(*msg) || !(msg->ifm_flags & IFF_UP)) continue;
                char name[IFNAMSIZ];
                if (if_indextoname(msg->ifm_index, name) && !strncmp(name, "en", 2)) {
                    s.received += msg->ifm_data.ifi_ibytes;
                    s.sent += msg->ifm_data.ifi_obytes;
                    s.hasNetwork = 1;
                }
            }
        }
        free(buffer);
    }
    if (s.hasNetwork) return s;
    struct ifaddrs *head;
    if (!getifaddrs(&head)) {
        for (struct ifaddrs *p=head; p; p=p->ifa_next) {
            if (!p->ifa_addr || p->ifa_addr->sa_family != AF_LINK || !p->ifa_data ||
                !(p->ifa_flags & IFF_UP) || strncmp(p->ifa_name, "en", 2)) continue;
            struct if_data *data = p->ifa_data;
            s.received += data->ifi_ibytes;
            s.sent += data->ifi_obytes;
            s.hasNetwork = 1;
        }
        freeifaddrs(head);
    }
    return s;
}

int lsProcesses(LSProc *out, int capacity) {
    pid_t *pids = calloc(capacity, sizeof(pid_t));
    if (!pids) return 0;
    // BSD process names are often available even when detailed counters are private.
    int mib[] = {CTL_KERN, KERN_PROC, KERN_PROC_ALL, 0};
    size_t sz = 0;
    struct kinfo_proc *info = NULL;
    if (!sysctl(mib, 4, NULL, &sz, NULL, 0) && sz > 0) {
        sz += 64 * sizeof(struct kinfo_proc);
        info = malloc(sz);
        if (info && sysctl(mib, 4, info, &sz, NULL, 0)) {
            free(info);
            info = NULL;
        }
    }
    int n = proc_listallpids(pids, capacity * sizeof(pid_t)), count = 0;
    mach_timebase_info_data_t base;
    mach_timebase_info(&base);
    for (int i=0; i<n && i<capacity; i++) {
        int pid = pids[i];
        if (pid <= 0) continue;
        LSProc *r = &out[count++];
        *r = (LSProc){ .pid = pid };
        proc_name(pid, r->name, sizeof(r->name));
        if (!r->name[0] && info) {
            for (size_t k=0; k<sz/sizeof(*info); k++) {
                if (info[k].kp_proc.p_pid != pid) continue;
                strlcpy(r->name, info[k].kp_proc.p_comm, sizeof(r->name));
                break;
            }
        }
        struct rusage_info_v2 u;
        if (!proc_pid_rusage(pid, RUSAGE_INFO_V2, (rusage_info_t *)&u)) {
            r->birth = u.ri_proc_start_abstime;
            r->memory = u.ri_phys_footprint;
            r->timeNS = (uint64_t)((u.ri_user_time + u.ri_system_time) * (double)base.numer/base.denom);
            r->readBytes = u.ri_diskio_bytesread;
            r->writtenBytes = u.ri_diskio_byteswritten;
            r->hasUsage = 1;
        }
        struct proc_taskinfo t;
        if (proc_pidinfo(pid, PROC_PIDTASKINFO, 0, &t, sizeof(t)) == sizeof(t))
            r->threads = t.pti_threadnum;
    }
    free(info);
    free(pids);
    return count;
}

// Hover needs just the CPU clocks of visible apps, not the system process list.
uint64_t lsAppCPU(int pid) {
    struct rusage_info_v2 u;
    if (pid <= 0 || proc_pid_rusage(pid, RUSAGE_INFO_V2, (rusage_info_t *)&u)) return 0;
    mach_timebase_info_data_t base;
    mach_timebase_info(&base);
    return (uint64_t)((u.ri_user_time + u.ri_system_time) * (double)base.numer/base.denom);
}
