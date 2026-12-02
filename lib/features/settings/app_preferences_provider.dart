import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppPreferencesState {
  const AppPreferencesState({
    this.themeMode = ThemeMode.dark,
    this.alightingAlarmStops = 2,
    this.recentSearches = const [],
  });

  final ThemeMode themeMode;
  final int alightingAlarmStops;
  final List<String> recentSearches;

  AppPreferencesState copyWith({
    ThemeMode? themeMode,
    int? alightingAlarmStops,
    List<String>? recentSearches,
  }) {
    return AppPreferencesState(
      themeMode: themeMode ?? this.themeMode,
      alightingAlarmStops: alightingAlarmStops ?? this.alightingAlarmStops,
      recentSearches: recentSearches ?? this.recentSearches,
    );
  }
}

class AppPreferencesNotifier extends StateNotifier<AppPreferencesState> {
  AppPreferencesNotifier() : super(const AppPreferencesState()) {
    _load();
  }

  static const String _themeModeKey = 'noponto_theme_mode';
  static const String _alarmStopsKey = 'noponto_alighting_alarm_stops';
  static const String _recentSearchesKey = 'noponto_recent_searches';
  static const int _maxRecentSearches = 8;

  Future<void> _load() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final themeRaw = prefs.getString(_themeModeKey);
      final alarmStops = (prefs.getInt(_alarmStopsKey) ?? 2).clamp(1, 3);
      final recents = prefs.getStringList(_recentSearchesKey) ?? const [];

      final mode = switch (themeRaw) {
        'light' => ThemeMode.light,
        'system' => ThemeMode.system,
        _ => ThemeMode.dark,
      };

      if (!mounted) return;
      state = state.copyWith(
        themeMode: mode,
        alightingAlarmStops: alarmStops,
        recentSearches: recents,
      );
    } catch (_) {}
  }

  Future<void> setThemeMode(ThemeMode mode) async {
    state = state.copyWith(themeMode: mode);
    try {
      final prefs = await SharedPreferences.getInstance();
      final value = switch (mode) {
        ThemeMode.light => 'light',
        ThemeMode.system => 'system',
        ThemeMode.dark => 'dark',
      };
      await prefs.setString(_themeModeKey, value);
    } catch (_) {}
  }

  Future<void> toggleDarkLight(bool isCurrentlyDark) {
    return setThemeMode(isCurrentlyDark ? ThemeMode.light : ThemeMode.dark);
  }

  Future<void> setAlightingAlarmStops(int stops) async {
    final clamped = stops.clamp(1, 3);
    state = state.copyWith(alightingAlarmStops: clamped);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setInt(_alarmStopsKey, clamped);
    } catch (_) {}
  }

  Future<void> addRecentSearch(String rawQuery) async {
    final trimmed = rawQuery.trim();
    if (trimmed.isEmpty) return;

    final updated = [
      trimmed,
      ...state.recentSearches.where(
        (item) => item.toLowerCase() != trimmed.toLowerCase(),
      ),
    ].take(_maxRecentSearches).toList();

    state = state.copyWith(recentSearches: updated);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_recentSearchesKey, updated);
    } catch (_) {}
  }

  Future<void> removeRecentSearch(String query) async {
    final updated = state.recentSearches
        .where((item) => item != query)
        .toList();
    state = state.copyWith(recentSearches: updated);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setStringList(_recentSearchesKey, updated);
    } catch (_) {}
  }

  Future<void> clearRecentSearches() async {
    state = state.copyWith(recentSearches: const []);
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove(_recentSearchesKey);
    } catch (_) {}
  }
}

final appPreferencesProvider =
    StateNotifierProvider<AppPreferencesNotifier, AppPreferencesState>((ref) {
  return AppPreferencesNotifier();
});
