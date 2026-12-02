import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/config/app_config.dart';
import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../map/providers/app_providers.dart';
import '../updates/app_changelog.dart';
import '../updates/app_update_provider.dart';
import '../updates/changelog_modal.dart';
import '../updates/update_available_modal.dart';
import 'app_preferences_provider.dart';

Future<void> showAppSettingsSheet(BuildContext context) {
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (_) => const AppSettingsSheet(),
  );
}

class AppSettingsSheet extends ConsumerStatefulWidget {
  const AppSettingsSheet({super.key});

  @override
  ConsumerState<AppSettingsSheet> createState() => _AppSettingsSheetState();
}

class _AppSettingsSheetState extends ConsumerState<AppSettingsSheet> {
  bool _syncingData = false;
  String? _syncedVersion;

  @override
  void initState() {
    super.initState();
    _loadSyncedVersion();
  }

  Future<void> _loadSyncedVersion() async {
    try {
      final version = await ref.read(localDbProvider).getSyncedVersion();
      if (!mounted) return;
      setState(() => _syncedVersion = version);
    } catch (_) {}
  }

  Future<void> _syncOfflineBundle() async {
    if (_syncingData) return;
    setState(() => _syncingData = true);
    try {
      final repo = ref.read(transitRepositoryProvider);
      final result = await repo.syncStaticBundle();
      await ref.read(mapStateProvider.notifier).refreshNearbyStops();
      if (!mounted) return;
      setState(() {
        _syncingData = false;
        _syncedVersion = result.version ?? _syncedVersion;
      });
      final message = result.offlineFallback
          ? 'Sem conexão com a API. Usando dados offline salvos.'
          : result.updated
              ? 'Base de linhas e paradas atualizada com sucesso!'
              : 'Base de linhas e paradas já está atualizada.';
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(message)),
      );
    } catch (_) {
      if (!mounted) return;
      setState(() => _syncingData = false);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não foi possível sincronizar os dados agora.'),
        ),
      );
    }
  }

  Future<void> _checkUpdatesManually() async {
    final notifier = ref.read(appUpdateProvider.notifier);
    final release = await notifier.checkForUpdates(userInitiated: true);
    if (!mounted) return;

    final currentState = ref.read(appUpdateProvider);
    if (release != null) {
      notifier.markUpdatePromptShown();
      await showUpdateAvailableModal(
        context: context,
        release: release,
        currentVersion: currentState.currentVersion,
        onSkipVersion: () => notifier.dismissVersion(release.version),
      );
    } else if (currentState.checkFailed) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Não foi possível verificar atualizações agora.'),
        ),
      );
    } else {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Você já está na versão mais recente (v${currentState.currentVersion}).',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final np = context.npColors;
    final cs = Theme.of(context).colorScheme;
    final screenWidth = MediaQuery.of(context).size.width;
    final prefs = ref.watch(appPreferencesProvider);
    final updateState = ref.watch(appUpdateProvider);

    return Center(
      heightFactor: 1,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: screenWidth >= 760 ? 520 : double.infinity,
          maxHeight: MediaQuery.of(context).size.height * 0.86,
        ),
        child: Container(
          decoration: BoxDecoration(
            color: np.sheetSurface,
            borderRadius: const BorderRadius.vertical(
              top: Radius.circular(AppSpacing.radiusSheet),
            ),
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: cs.onSurface.withValues(alpha: 0.22),
                      borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    ClipRRect(
                      borderRadius: BorderRadius.circular(14),
                      child: Image.asset(
                        'assets/images/noponto_logo.png',
                        width: 44,
                        height: 44,
                        fit: BoxFit.cover,
                        errorBuilder: (_, __, ___) => Container(
                          width: 44,
                          height: 44,
                          color: np.transitBlueContainer,
                          child: Icon(
                            Icons.directions_bus_rounded,
                            color: np.transitBlue,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'NoPonto',
                            style: Theme.of(context)
                                .textTheme
                                .titleLarge
                                ?.copyWith(fontWeight: FontWeight.w800),
                          ),
                          Text(
                            'Versão v${updateState.currentVersion} (${AppConfig.appBuildNumber})',
                            style: TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                              color: np.mutedText,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton.filledTonal(
                      style: IconButton.styleFrom(
                        backgroundColor: np.cardSurface,
                      ),
                      icon: const Icon(Icons.close_rounded, size: 20),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Container(
                  padding: const EdgeInsets.all(15),
                  decoration: BoxDecoration(
                    color: updateState.hasUpdate
                        ? np.liveGreenContainer
                        : np.cardSurface,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          Icon(
                            updateState.hasUpdate
                                ? Icons.system_update_rounded
                                : Icons.verified_rounded,
                            size: 20,
                            color: updateState.hasUpdate
                                ? np.liveGreen
                                : np.transitBlue,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              updateState.hasUpdate
                                  ? 'Nova versão v${updateState.availableRelease!.version} disponível!'
                                  : 'Atualizações do aplicativo',
                              style: TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w800,
                                color: updateState.hasUpdate
                                    ? np.liveGreen
                                    : cs.onSurface,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      Text(
                        updateState.hasUpdate
                            ? 'Baixe agora a versão mais recente diretamente pelo GitHub.'
                            : 'Verifique se há uma nova versão publicada no GitHub.',
                        style: TextStyle(
                          fontSize: 12,
                          color: np.mutedText,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          FilledButton.icon(
                            style: FilledButton.styleFrom(
                              backgroundColor: updateState.hasUpdate
                                  ? NoPontoColors.accentGreen
                                  : np.transitBlue,
                              foregroundColor: updateState.hasUpdate
                                  ? const Color(0xFF051B10)
                                  : Colors.white,
                            ),
                            onPressed: updateState.isChecking
                                ? null
                                : () async {
                                    if (updateState.hasUpdate) {
                                      final rel = updateState.availableRelease!;
                                      await showUpdateAvailableModal(
                                        context: context,
                                        release: rel,
                                        currentVersion:
                                            updateState.currentVersion,
                                        onSkipVersion: () => ref
                                            .read(appUpdateProvider.notifier)
                                            .dismissVersion(rel.version),
                                      );
                                    } else {
                                      await _checkUpdatesManually();
                                    }
                                  },
                            icon: updateState.isChecking
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                      color: Colors.white,
                                    ),
                                  )
                                : Icon(
                                    updateState.hasUpdate
                                        ? Icons.download_rounded
                                        : Icons.refresh_rounded,
                                    size: 18,
                                  ),
                            label: Text(
                              updateState.isChecking
                                  ? 'Verificando...'
                                  : updateState.hasUpdate
                                      ? 'Baixar atualização'
                                      : 'Verificar agora',
                              style: const TextStyle(
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ),
                          OutlinedButton.icon(
                            onPressed: () {
                              showChangelogModal(
                                context: context,
                                changelog: AppChangelog.forVersion(
                                  updateState.currentVersion,
                                ),
                              );
                            },
                            icon: const Icon(
                              Icons.auto_awesome_rounded,
                              size: 16,
                            ),
                            label: const Text('Novidades'),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                Text(
                  'APARÊNCIA',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.85,
                    color: np.mutedText,
                  ),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    ChoiceChip(
                      avatar: const Icon(Icons.dark_mode_rounded, size: 16),
                      label: const Text('Escuro'),
                      selected: prefs.themeMode == ThemeMode.dark,
                      onSelected: (_) => ref
                          .read(appPreferencesProvider.notifier)
                          .setThemeMode(ThemeMode.dark),
                    ),
                    ChoiceChip(
                      avatar: const Icon(Icons.light_mode_rounded, size: 16),
                      label: const Text('Claro'),
                      selected: prefs.themeMode == ThemeMode.light,
                      onSelected: (_) => ref
                          .read(appPreferencesProvider.notifier)
                          .setThemeMode(ThemeMode.light),
                    ),
                    ChoiceChip(
                      avatar: const Icon(Icons.brightness_auto_rounded, size: 16),
                      label: const Text('Sistema'),
                      selected: prefs.themeMode == ThemeMode.system,
                      onSelected: (_) => ref
                          .read(appPreferencesProvider.notifier)
                          .setThemeMode(ThemeMode.system),
                    ),
                  ],
                ),
                const SizedBox(height: 18),
                Text(
                  'ALARME DE DESEMBARQUE (MODO SONECA)',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.85,
                    color: np.mutedText,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Escolha com quantas paradas de antecedência o alarme deve tocar.',
                  style: TextStyle(fontSize: 12, color: np.mutedText),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [1, 2, 3].map((stops) {
                    return ChoiceChip(
                      label: Text(
                        stops == 1 ? '1 parada antes' : '$stops paradas antes',
                      ),
                      selected: prefs.alightingAlarmStops == stops,
                      onSelected: (_) => ref
                          .read(appPreferencesProvider.notifier)
                          .setAlightingAlarmStops(stops),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 18),
                Text(
                  'DADOS E ARMAZENAMENTO',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.85,
                    color: np.mutedText,
                  ),
                ),
                const SizedBox(height: 8),
                Material(
                  color: np.cardSurface,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
                  clipBehavior: Clip.antiAlias,
                  child: Column(
                    children: [
                      ListTile(
                        leading: Icon(
                          Icons.sync_rounded,
                          color: np.transitBlue,
                        ),
                        title: const Text(
                          'Sincronizar linhas e paradas',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        subtitle: Text(
                          _syncedVersion != null
                              ? 'Base offline: $_syncedVersion'
                              : 'Atualizar catálogo local da API',
                          style: TextStyle(fontSize: 12, color: np.mutedText),
                        ),
                        trailing: _syncingData
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(strokeWidth: 2),
                              )
                            : const Icon(Icons.chevron_right_rounded),
                        onTap: _syncingData ? null : _syncOfflineBundle,
                      ),
                      Divider(height: 1, color: np.subtleOutline),
                      ListTile(
                        leading: Icon(
                          Icons.history_rounded,
                          color: np.mutedText,
                        ),
                        title: const Text(
                          'Limpar buscas recentes',
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        subtitle: Text(
                          prefs.recentSearches.isEmpty
                              ? 'Nenhuma busca recente salva'
                              : '${prefs.recentSearches.length} item(ns) no histórico',
                          style: TextStyle(fontSize: 12, color: np.mutedText),
                        ),
                        onTap: prefs.recentSearches.isEmpty
                            ? null
                            : () async {
                                await ref
                                    .read(appPreferencesProvider.notifier)
                                    .clearRecentSearches();
                                if (!context.mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  const SnackBar(
                                    content: Text('Buscas recentes removidas.'),
                                  ),
                                );
                              },
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Center(
                  child: Text(
                    'NoPonto v${updateState.currentVersion} · Código aberto no GitHub',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: np.mutedText,
                    ),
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
