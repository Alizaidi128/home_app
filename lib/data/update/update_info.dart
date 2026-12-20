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

  /// Hex SHA-256 of the file, when GitHub gave one.
  final String? sha256;

  /// The file each platform downloads, as named by the release workflow.
  static const androidAsset = 'home-app-android.apk';
  static const windowsAsset = 'home-app-windows.zip';

  /// Reads GitHub's "latest release" JSON. Null when it is not a release this
  /// app understands or has no file for [assetName].
  static UpdateInfo? fromRelease(Map<String, dynamic> json, String assetName) {
    final version = Version.tryParse('${json['tag_name'] ?? ''}');
    if (version == null) return null;
    final assets = (json['assets'] as List?) ?? const [];
    for (final a in assets) {
      if (a is! Map || a['name'] != assetName) continue;
      final url = a['browser_download_url'];
      if (url is! String || !url.startsWith('https://')) return null;
      final digest = '${a['digest'] ?? ''}';
      return UpdateInfo(
        version: version,
        notes: '${json['body'] ?? ''}'.trim(),
        fileName: assetName,
        url: url,
        size: (a['size'] as num?)?.toInt() ?? 0,
        sha256: digest.startsWith('sha256:') ? digest.substring(7) : null,
      );
    }
    return null;
  }
}
