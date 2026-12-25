#pragma once
#include <stdbool.h>

/// Controls one SMC key only: CHIE, which disconnects the wall adapter in software.
/// Returns 1 when the adapter is cut, 0 when it is connected, -1 when unavailable.
int cl_adapter_read_cut(void);
/// Needs root. Returns true only when reading the key back confirms the change.
bool cl_adapter_set_cut(bool cut);
