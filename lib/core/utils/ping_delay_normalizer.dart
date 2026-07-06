/// libbox urltest failure sentinel (UINT16_MAX).
const int kUrlTestDelayFailure = 65535;

/// Normalizes urltest delay from libbox/sing-box.
///
/// Returns `null` for failures, sentinel values, and invalid inputs.
/// libbox reports `0` before urltest completes — not a real RTT.
int? normalizeUrlTestDelay(int? ms) {
  if (ms == null || ms <= 0 || ms >= kUrlTestDelayFailure) return null;
  return ms;
}

/// Sanitizes a ping map in place semantics (returns new map).
Map<String, int?> sanitizePingMap(Map<String, int?> map) {
  return {
    for (final entry in map.entries)
      entry.key: normalizeUrlTestDelay(entry.value),
  };
}
