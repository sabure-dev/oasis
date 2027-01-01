class AppUpdateResult {
  final bool ok;
  final String? error;

  const AppUpdateResult({required this.ok, this.error});
}

class AppUpdateInfo {
  final String version;
  final String currentVersion;
  final String apkUrl;
  final String notes;
  final int sizeBytes;

  const AppUpdateInfo({
    required this.version,
    required this.currentVersion,
    required this.apkUrl,
    required this.notes,
    this.sizeBytes = 0,
  });
}

/// Compares semantic versions like `v1.2.3+4` vs `1.2.3+2`.
/// Returns true when [remote] is strictly newer than [local].
bool isRemoteVersionNewer(String remote, String local) {
  List<int> parseParts(String raw) {
    final cleaned = raw.trim().replaceFirst(RegExp(r'^v', caseSensitive: false), '');
    final splitBuild = cleaned.split('+');
    final nums = splitBuild.first
        .split('.')
        .map((p) => int.tryParse(p.replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
        .toList();
    while (nums.length < 3) {
      nums.add(0);
    }
    final build = splitBuild.length > 1
        ? (int.tryParse(splitBuild[1].replaceAll(RegExp(r'[^0-9]'), '')) ?? 0)
        : 0;
    return [nums[0], nums[1], nums[2], build];
  }

  final r = parseParts(remote);
  final l = parseParts(local);
  for (var i = 0; i < 4; i++) {
    if (r[i] != l[i]) return r[i] > l[i];
  }
  return false;
}
