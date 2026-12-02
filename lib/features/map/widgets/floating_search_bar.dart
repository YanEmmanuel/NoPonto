import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/favorite_icon_helper.dart';
import '../../../core/utils/freshness_helper.dart';
import '../../../data/models/favorite_item.dart';
import '../../favorites/favorite_editor_sheet.dart';
import '../../favorites/favorites_provider.dart';
import '../../settings/app_preferences_provider.dart';
import '../../trip/trip_controller.dart';
import '../../updates/app_update_provider.dart';
import '../providers/app_providers.dart';

class FloatingSearchBar extends ConsumerWidget {
  const FloatingSearchBar({
    super.key,
    required this.onSearchTap,
    required this.onWhereToTap,
    required this.onFavoriteTap,
    required this.onStarterHintTap,
    required this.onSettingsTap,
  });

  final VoidCallback onSearchTap;
  final VoidCallback onWhereToTap;
  final ValueChanged<FavoriteItem> onFavoriteTap;
  final ValueChanged<String> onStarterHintTap;
  final VoidCallback onSettingsTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final isDark = Theme.of(context).brightness == Brightness.dark;
    final palette = context.npColors;
    final selectedRoute =
        ref.watch(mapStateProvider.select((s) => s.selectedRoute));
    final favorites = ref.watch(favoritesProvider);
    final activeTrip = ref.watch(tripControllerProvider);
    final hasUpdate = ref.watch(appUpdateProvider.select((s) => s.hasUpdate));

    return SafeArea(
      bottom: false,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Material(
                    color: palette.pillSurface,
                    elevation: isDark ? 6 : 4,
                    shadowColor: const Color(0x33000000),
                    borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
                    child: InkWell(
                      borderRadius:
                          BorderRadius.circular(AppSpacing.radiusPill),
                      onTap: onSearchTap,
                      child: SizedBox(
                        height: 52,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 0, 8, 0),
                          child: Row(
                            children: [
                              if (selectedRoute != null)
                                Container(
                                  width: 32,
                                  height: 32,
                                  decoration: BoxDecoration(
                                    color: palette.transitBlueContainer,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Icon(
                                    Icons.directions_bus_rounded,
                                    size: 18,
                                    color: palette.transitBlue,
                                  ),
                                )
                              else
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(10),
                                  child: Image.asset(
                                    'assets/images/noponto_logo.png',
                                    width: 32,
                                    height: 32,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) => const Icon(
                                      Icons.directions_bus_rounded,
                                      size: 18,
                                    ),
                                  ),
                                ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Text(
                                  selectedRoute != null
                                      ? 'Linha ${selectedRoute.summary.shortNumber} · ${selectedRoute.summary.name}'
                                      : 'Buscar linha, bairro ou parada...',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: Theme.of(context)
                                      .textTheme
                                      .bodyLarge
                                      ?.copyWith(
                                        fontWeight: selectedRoute != null
                                            ? FontWeight.w700
                                            : FontWeight.w500,
                                        color: selectedRoute != null
                                            ? Theme.of(context)
                                                .colorScheme
                                                .onSurface
                                            : palette.mutedText,
                                      ),
                                ),
                              ),
                              if (selectedRoute != null)
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  icon:
                                      const Icon(Icons.close_rounded, size: 19),
                                  onPressed: () => ref
                                      .read(mapStateProvider.notifier)
                                      .clearSelectedRoute(),
                                )
                              else
                                Stack(
                                  clipBehavior: Clip.none,
                                  children: [
                                    IconButton(
                                      tooltip: 'Configurações e sobre',
                                      visualDensity: VisualDensity.compact,
                                      icon: Icon(
                                        Icons.tune_rounded,
                                        size: 20,
                                        color: palette.mutedText,
                                      ),
                                      onPressed: onSettingsTap,
                                    ),
                                    if (hasUpdate)
                                      Positioned(
                                        right: 7,
                                        top: 7,
                                        child: Container(
                                          width: 8,
                                          height: 8,
                                          decoration: BoxDecoration(
                                            color: NoPontoColors.accentGreen,
                                            shape: BoxShape.circle,
                                            border: Border.all(
                                              color: palette.pillSurface,
                                              width: 1.5,
                                            ),
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Material(
                  color: palette.pillSurface,
                  elevation: isDark ? 6 : 4,
                  shadowColor: const Color(0x33000000),
                  shape: const CircleBorder(),
                  child: SizedBox(
                    width: 52,
                    height: 52,
                    child: IconButton(
                      tooltip: isDark ? 'Modo claro' : 'Modo escuro',
                      icon: AnimatedSwitcher(
                        duration: const Duration(milliseconds: 220),
                        child: Icon(
                          isDark
                              ? Icons.light_mode_rounded
                              : Icons.dark_mode_rounded,
                          key: ValueKey<bool>(isDark),
                          size: 21,
                        ),
                      ),
                      onPressed: () {
                        ref
                            .read(appPreferencesProvider.notifier)
                            .toggleDarkLight(isDark);
                      },
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            SingleChildScrollView(
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  _OrganicQuickPill(
                    icon: Icons.explore_rounded,
                    text: 'Para onde vamos?',
                    backgroundColor: palette.transitBlueContainer,
                    textColor: palette.transitBlue,
                    onTap: onWhereToTap,
                  ),
                  const SizedBox(width: 8),
                  if (activeTrip != null) ...[
                    _IntegrationCountdownPill(
                      onTap: () => ref
                          .read(mapStateProvider.notifier)
                          .selectRoute(activeTrip.routeCode),
                    ),
                    const SizedBox(width: 8),
                  ],
                  if (favorites.isNotEmpty)
                    ...favorites.map(
                      (fav) => Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: _OrganicQuickPill(
                          icon: FavoriteIconHelper.resolveIcon(fav.emoji),
                          text: fav.label,
                          backgroundColor: palette.pillSurface,
                          onTap: () => onFavoriteTap(fav),
                          onLongPress: () {
                            showModalBottomSheet<void>(
                              context: context,
                              isScrollControlled: true,
                              backgroundColor: Colors.transparent,
                              builder: (_) => FavoriteEditorSheet(
                                kind: fav.kind,
                                refCode: fav.refCode,
                                defaultLabel: fav.label,
                              ),
                            );
                          },
                        ),
                      ),
                    )
                  else ...[
                    _OrganicQuickPill(
                      icon: Icons.home_rounded,
                      text: 'Ponto de Casa',
                      backgroundColor: palette.pillSurface,
                      onTap: () => onStarterHintTap(''),
                    ),
                    const SizedBox(width: 8),
                    _OrganicQuickPill(
                      icon: Icons.school_rounded,
                      text: 'Parada UFPB',
                      backgroundColor: palette.pillSurface,
                      onTap: () => onStarterHintTap('UFPB'),
                    ),
                    const SizedBox(width: 8),
                    _OrganicQuickPill(
                      icon: Icons.work_rounded,
                      text: 'Trabalho',
                      backgroundColor: palette.pillSurface,
                      onTap: () => onStarterHintTap('Centro'),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _IntegrationCountdownPill extends ConsumerWidget {
  const _IntegrationCountdownPill({required this.onTap});

  final VoidCallback onTap;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trip = ref.watch(tripControllerProvider);
    final now = ref.watch(liveClockProvider).valueOrNull ?? DateTime.now();
    if (trip == null) return const SizedBox.shrink();
    final palette = context.npColors;
    final mins = trip.remainingIntegration(now).inMinutes;

    return _OrganicQuickPill(
      icon: Icons.timer_rounded,
      text: 'Integração ${FreshnessHelper.formatDurationCompact(mins)}',
      backgroundColor: palette.liveGreenContainer,
      textColor: palette.liveGreen,
      onTap: onTap,
    );
  }
}

class _OrganicQuickPill extends StatefulWidget {
  const _OrganicQuickPill({
    required this.icon,
    required this.text,
    required this.backgroundColor,
    required this.onTap,
    this.textColor,
    this.onLongPress,
  });

  final IconData icon;
  final String text;
  final Color backgroundColor;
  final Color? textColor;
  final VoidCallback onTap;
  final VoidCallback? onLongPress;

  @override
  State<_OrganicQuickPill> createState() => _OrganicQuickPillState();
}

class _OrganicQuickPillState extends State<_OrganicQuickPill> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final fg = widget.textColor ?? Theme.of(context).colorScheme.onSurface;
    return AnimatedScale(
      scale: _pressed ? 0.94 : 1.0,
      duration: const Duration(milliseconds: 110),
      curve: Curves.easeOutCubic,
      child: Material(
        color: widget.backgroundColor,
        elevation: 3,
        shadowColor: const Color(0x28000000),
        shape: const StadiumBorder(),
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: widget.onTap,
          onLongPress: widget.onLongPress,
          onHighlightChanged: (v) => setState(() => _pressed = v),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 9),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(widget.icon, size: 15, color: fg),
                const SizedBox(width: 6),
                Text(
                  widget.text,
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                        fontSize: 12.5,
                        color: widget.textColor,
                      ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
