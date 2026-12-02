import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/app_config.dart';
import 'app_changelog.dart';
import 'app_update_service.dart';

class AppUpdateState {
  const AppUpdateState({
    this.currentVersion = AppConfig.appVersion,
    this.availableRelease,
    this.shouldPromptUpdate = false,
    this.isChecking = false,
    this.checkFailed = false,
    this.lastCheckedAt,
    this.pendingChangelog,
  });

  final String currentVersion;
  final ReleaseInfo? availableRelease;
  final bool shouldPromptUpdate;
  final bool isChecking;
  final bool checkFailed;
  final DateTime? lastCheckedAt;
  final VersionChangelog? pendingChangelog;

  bool get hasUpdate => availableRelease != null;

  AppUpdateState copyWith({
    String? currentVersion,
    ReleaseInfo? availableRelease,
    bool clearAvailableRelease = false,
    bool? shouldPromptUpdate,
    bool? isChecking,
    bool? checkFailed,
    DateTime? lastCheckedAt,
    VersionChangelog? pendingChangelog,
    bool clearPendingChangelog = false,
  }) {
    return AppUpdateState(
      currentVersion: currentVersion ?? this.currentVersion,
      availableRelease: clearAvailableRelease
          ? null
          : (availableRelease ?? this.availableRelease),
      shouldPromptUpdate: shouldPromptUpdate ?? this.shouldPromptUpdate,
      isChecking: isChecking ?? this.isChecking,
      checkFailed: checkFailed ?? this.checkFailed,
      lastCheckedAt: lastCheckedAt ?? this.lastCheckedAt,
      pendingChangelog: clearPendingChangelog
          ? null
          : (pendingChangelog ?? this.pendingChangelog),
    );
  }
}

class AppUpdateNotifier extends StateNotifier<AppUpdateState> {
  AppUpdateNotifier(this._service) : super(const AppUpdateState());

  final AppUpdateService _service;
  bool _initialized = false;

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    final currentVersion = await _service.getCurrentVersion();
    final lastSeen = await _service.getLastSeenVersion();
    final normalizedLastSeen =
        lastSeen != null ? AppChangelog.normalizeVersion(lastSeen) : null;
    final shouldShowChangelog =
        normalizedLastSeen == null || normalizedLastSeen != currentVersion;

    if (!mounted) return;
    state = state.copyWith(
      currentVersion: currentVersion,
      pendingChangelog:
          shouldShowChangelog ? AppChangelog.forVersion(currentVersion) : null,
    );

    await checkForUpdates(userInitiated: false);
  }

  Future<ReleaseInfo?> checkForUpdates({bool userInitiated = false}) async {
    if (state.isChecking) return state.availableRelease;

    state = state.copyWith(isChecking: true, checkFailed: false);
    try {
      final currentVersion = await _service.getCurrentVersion();
      final release = await _service.fetchLatestRelease();
      final now = DateTime.now();

      if (!mounted) return null;

      if (release != null && isNewerVersion(release.version, currentVersion)) {
        final dismissedVersion = await _service.getDismissedUpdateVersion();
        final isDismissed =
            dismissedVersion != null && dismissedVersion == release.version;

        if (!mounted) return release;
        state = state.copyWith(
          currentVersion: currentVersion,
          availableRelease: release,
          shouldPromptUpdate: userInitiated || !isDismissed,
          isChecking: false,
          checkFailed: false,
          lastCheckedAt: now,
        );
        return release;
      }

      state = state.copyWith(
        currentVersion: currentVersion,
        clearAvailableRelease: true,
        shouldPromptUpdate: false,
        isChecking: false,
        checkFailed: false,
        lastCheckedAt: now,
      );
      return null;
    } catch (_) {
      if (!mounted) return null;
      state = state.copyWith(
        isChecking: false,
        checkFailed: true,
        lastCheckedAt: DateTime.now(),
      );
      return null;
    }
  }

  void markUpdatePromptShown() {
    if (!state.shouldPromptUpdate) return;
    state = state.copyWith(shouldPromptUpdate: false);
  }

  Future<void> dismissVersion(String version) async {
    await _service.setDismissedUpdateVersion(version);
    if (!mounted) return;
    state = state.copyWith(shouldPromptUpdate: false);
  }

  Future<void> markChangelogSeen() async {
    await _service.setLastSeenVersion(state.currentVersion);
    if (!mounted) return;
    state = state.copyWith(clearPendingChangelog: true);
  }
}

final appUpdateServiceProvider = Provider<AppUpdateService>((ref) {
  return AppUpdateService();
});

final appUpdateProvider =
    StateNotifierProvider<AppUpdateNotifier, AppUpdateState>((ref) {
  return AppUpdateNotifier(ref.watch(appUpdateServiceProvider));
});
