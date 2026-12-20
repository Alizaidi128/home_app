/// A version number like 1.4.2. Anything after the third number is ignored.
class Version implements Comparable<Version> {
  const Version(this.major, this.minor, this.patch);
  final int major;
  final int minor;
  final int patch;

  /// "v1.2.3", "1.2.3" or "1.2.3+4"; null when it is not a version.
  static Version? tryParse(String text) {
    final m = RegExp(r'^v?(\d+)\.(\d+)\.(\d+)').firstMatch(text.trim());
    if (m == null) return null;
    return Version(
      int.parse(m.group(1)!),
      int.parse(m.group(2)!),
      int.parse(m.group(3)!),
    );
  }

  @override
  int compareTo(Version other) {
    if (major != other.major) return major.compareTo(other.major);
    if (minor != other.minor) return minor.compareTo(other.minor);
    return patch.compareTo(other.patch);
  }

  bool operator >(Version other) => compareTo(other) > 0;

  @override
  bool operator ==(Object other) => other is Version && compareTo(other) == 0;

  @override
  int get hashCode => Object.hash(major, minor, patch);

  @override
  String toString() => '$major.$minor.$patch';
}

/// What a release offers for one platform.
class UpdateInfo {
  const UpdateInfo({
    required this.version,
    required this.notes,
    required this.fileName,
    required this.url,
    required this.size,
    this.sha256,
  });

  final Version version;
  final String notes;
  final String fileName;
  final String url;
  final int size;

  /// Hex SHA-256 of the file, from latest.json.
  final String? sha256;

  /// The platform names used in `latest.json`.
  static const android = 'android';
  static const windows = 'windows';

  /// Reads `latest.json`, the small file every release publishes next to the
  /// app files (see `.github/workflows/release.yml`):
  /// `{"version": "1.2.0", "notes": "...", "android": {"file", "size",
  /// "sha256"}, "windows": {...}}`. Null when it is not understood or has no
  /// entry for [platform]. The download link is built here, from the repository
  /// and the version, so the file can only come from this repository's release.
  static UpdateInfo? fromManifest(
    Map<String, dynamic> json,
    String platform,
    String repo,
  ) {
    final version = Version.tryParse('${json['version'] ?? ''}');
    final entry = json[platform];
    if (version == null || entry is! Map) return null;
    final file = '${entry['file'] ?? ''}';
    if (!RegExp(r'^[A-Za-z0-9._-]+$').hasMatch(file)) return null;
    final sha = '${entry['sha256'] ?? ''}'.toLowerCase();
    return UpdateInfo(
      version: version,
      notes: '${json['notes'] ?? ''}'.trim(),
      fileName: file,
      url: 'https://github.com/$repo/releases/download/v$version/$file',
      size: (entry['size'] as num?)?.toInt() ?? 0,
      sha256: RegExp(r'^[0-9a-f]{64}$').hasMatch(sha) ? sha : null,
    );
  }
}
