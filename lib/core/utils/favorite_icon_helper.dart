import 'package:flutter/material.dart';

class FavoriteIconOption {
  const FavoriteIconOption({
    required this.key,
    required this.icon,
    required this.label,
  });

  final String key;
  final IconData icon;
  final String label;
}

class FavoriteIconHelper {
  const FavoriteIconHelper._();

  static const List<FavoriteIconOption> options = [
    FavoriteIconOption(key: 'home', icon: Icons.home_rounded, label: 'Casa'),
    FavoriteIconOption(
      key: 'school',
      icon: Icons.school_rounded,
      label: 'Estudo',
    ),
    FavoriteIconOption(
      key: 'work',
      icon: Icons.work_rounded,
      label: 'Trabalho',
    ),
    FavoriteIconOption(
      key: 'bus',
      icon: Icons.directions_bus_rounded,
      label: 'Ônibus',
    ),
    FavoriteIconOption(key: 'star', icon: Icons.star_rounded, label: 'Favorito'),
    FavoriteIconOption(
      key: 'place',
      icon: Icons.place_rounded,
      label: 'Local',
    ),
    FavoriteIconOption(
      key: 'beach',
      icon: Icons.beach_access_rounded,
      label: 'Praia',
    ),
    FavoriteIconOption(
      key: 'hospital',
      icon: Icons.local_hospital_rounded,
      label: 'Saúde',
    ),
  ];

  static String normalizeKey(String raw) {
    final trimmed = raw.trim();
    for (final opt in options) {
      if (opt.key == trimmed) return opt.key;
    }
    if (trimmed.contains('home') || trimmed == '\u{1F3E0}') return 'home';
    if (trimmed.contains('school') || trimmed == '\u{1F393}') return 'school';
    if (trimmed.contains('work') || trimmed == '\u{1F4BC}') return 'work';
    if (trimmed.contains('bus') || trimmed == '\u{1F68C}') return 'bus';
    if (trimmed.contains('star') || trimmed == '\u{2B50}') return 'star';
    if (trimmed.contains('beach') || trimmed.startsWith('\u{1F3D6}')) {
      return 'beach';
    }
    if (trimmed.contains('hospital') || trimmed == '\u{1F3E5}') {
      return 'hospital';
    }
    return 'place';
  }

  static IconData resolveIcon(String raw) {
    final key = normalizeKey(raw);
    for (final opt in options) {
      if (opt.key == key) return opt.icon;
    }
    return Icons.place_rounded;
  }
}
