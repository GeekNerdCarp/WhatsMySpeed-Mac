#pragma once
#include <stdbool.h>
#include <stdint.h>

/// Reads 64-bit byte counters for one interface. Returns false if it is gone.
bool wms_read_counters(const char *name, uint64_t *in_bytes, uint64_t *out_bytes);
