import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../core/config/app_config.dart';
import 'app_changelog.dart';

class ReleaseInfo {
  const ReleaseInfo({
    required this.tagName,
    required this.version,
    required this.title,
    required this.body,
    required this.htmlUrl,
    required this.downloadUrl,
    this.assetName,
    this.assetSizeBytes,
    this.publishedAt,
  });

  final String tagName;
  final String version;
  final String title;
  final String body;
  final String htmlUrl;
  final String downloadUrl;
  final String? assetName;
  final int? assetSizeBytes;
  final DateTime? publishedAt;

  String? get formattedAssetSize {
    final bytes = assetSizeBytes;
    if (bytes == null || bytes <= 0) return null;
    final mb = bytes / (1024 * 1024);
    return '${mb.toStringAsFixed(1).replaceAll('.', ',')} MB';
  }

  factory ReleaseInfo.fromGitHubJson(
    Map<String, dynamic> json, {
    TargetPlatform? platform,
  }) {
    final tagName = (json['tag_name'] as String? ?? '').trim();
    final version = AppChangelog.normalizeVersion(tagName);
    final name = (json['name'] as String? ?? '').trim();
    final body = (json['body'] as String? ?? '').trim();
    final htmlUrl =
        (json['html_url'] as String? ?? AppConfig.githubReleasesPageUrl).trim();
    final publishedRaw = json['published_at'] as String?;

    final resolvedPlatform = platform ?? defaultTargetPlatform;
    final preferredExtension =
        !kIsWeb && resolvedPlatform == TargetPlatform.iOS ? '.ipa' : '.apk';

    String downloadUrl = htmlUrl;
    String? assetName;
    int? assetSizeBytes;

    final assets = json['assets'] as List<dynamic>? ?? const [];
    for (final rawAsset in assets) {
      if (rawAsset is! Map<String, dynamic>) continue;
      final candidateName = (rawAsset['name'] as String? ?? '').trim();
      final candidateUrl =
          (rawAsset['browser_download_url'] as String? ?? '').trim();
      if (candidateName.toLowerCase().endsWith(preferredExtension) &&
          candidateUrl.isNotEmpty) {
        downloadUrl = candidateUrl;
        assetName = candidateName;
        assetSizeBytes = (rawAsset['size'] as num?)?.toInt();
        break;
      }
    }

    return ReleaseInfo(
      tagName: tagName.isNotEmpty ? tagName : 'v$version',
      version: version,
      title: name.isNotEmpty ? name : 'NoPonto $tagName',
      body: body,
      htmlUrl: htmlUrl,
      downloadUrl: downloadUrl,
      assetName: assetName,
      assetSizeBytes: assetSizeBytes,
      publishedAt: publishedRaw != null ? DateTime.tryParse(publishedRaw) : null,
    );
  }
}

bool isNewerVersion(String latestVersion, String currentVersion) {
  final latestParts = _parseSemver(latestVersion);
  final currentParts = _parseSemver(currentVersion);
  if (latestParts.isEmpty || currentParts.isEmpty) return false;

  final maxLen =
      latestParts.length > currentParts.length ? latestParts.length : currentParts.length;
  for (var i = 0; i < maxLen; i++) {
    final latestPart = i < latestParts.length ? latestParts[i] : 0;
    final currentPart = i < currentParts.length ? currentParts[i] : 0;
    if (latestPart > currentPart) return true;
    if (latestPart < currentPart) return false;
  }
  return false;
}

List<int> _parseSemver(String raw) {
  final normalized = AppChangelog.normalizeVersion(raw);
  if (normalized.isEmpty) return const [];
  final parts = normalized.split('.');
  final parsed = <int>[];
  for (final part in parts) {
    final value = int.tryParse(part);
    if (value == null) return const [];
    parsed.add(value);
  }
  return parsed;
}

class AppUpdateService {
  AppUpdateService({Dio? dio})
      : _dio = dio ??
            Dio(
              BaseOptions(
                connectTimeout: const Duration(seconds: 6),
                receiveTimeout: const Duration(seconds: 10),
                headers: const {
                  'Accept': 'application/vnd.github+json',
                  'User-Agent': 'NoPonto-App',
                },
              ),
            );

  static const String _lastSeenVersionKey = 'noponto_last_seen_app_version';
  static const String _dismissedUpdateVersionKey =
      'noponto_dismissed_update_version';

  final Dio _dio;

  Future<String> getCurrentVersion() async {
    try {
      final info = await PackageInfo.fromPlatform();
      final normalized = AppChangelog.normalizeVersion(info.version);
      if (normalized.isNotEmpty) return normalized;
    } catch (_) {}
    return AppConfig.appVersion;
  }

  Future<ReleaseInfo?> fetchLatestRelease() async {
    final response = await _dio.get<Map<String, dynamic>>(
      AppConfig.githubLatestReleaseUrl,
    );
    final data = response.data;
    if (data == null) return null;
    if (data['draft'] == true || data['prerelease'] == true) return null;
    return ReleaseInfo.fromGitHubJson(data);
  }

  Future<String?> getLastSeenVersion() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_lastSeenVersionKey);
    } catch (_) {
      return null;
    }
  }

  Future<void> setLastSeenVersion(String version) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _lastSeenVersionKey,
        AppChangelog.normalizeVersion(version),
      );
    } catch (_) {}
  }

  Future<String?> getDismissedUpdateVersion() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getString(_dismissedUpdateVersionKey);
    } catch (_) {
      return null;
    }
  }

  Future<void> setDismissedUpdateVersion(String version) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        _dismissedUpdateVersionKey,
        AppChangelog.normalizeVersion(version),
      );
    } catch (_) {}
  }
}
