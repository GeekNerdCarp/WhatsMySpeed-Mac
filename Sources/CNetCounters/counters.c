#include "CNetCounters.h"
#include <sys/types.h>
#include <sys/socket.h>
#include <sys/sysctl.h>
#include <net/if.h>
#include <net/if_mib.h>

// The interface MIB is used on purpose: getifaddrs and NET_RT_IFLIST2 give
// unprivileged apps counters that wrap at 4 GB.
bool wms_read_counters(const char *name, uint64_t *in_bytes, uint64_t *out_bytes) {
    unsigned int index = if_nametoindex(name);
    if (index == 0) return false;
    struct ifmibdata data;
    size_t len = sizeof data;
    int mib[6] = {CTL_NET, PF_LINK, NETLINK_GENERIC, IFMIB_IFDATA, (int)index, IFDATA_GENERAL};
    if (sysctl(mib, 6, &data, &len, NULL, 0) != 0) return false;
    *in_bytes = data.ifmd_data.ifi_ibytes;
    *out_bytes = data.ifmd_data.ifi_obytes;
    return true;
}
