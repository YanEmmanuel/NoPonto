import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/freshness_helper.dart';
import '../../../data/models/favorite_item.dart';
import '../../../data/models/fleet_status.dart';
import '../../../data/models/live_vehicle.dart';
import '../../../data/models/transit_route.dart';
import '../../../data/models/transit_stop.dart';
import '../../community/report_bar.dart';
import '../../community/stop_presence_badge.dart';
import '../../favorites/favorite_editor_sheet.dart';
import '../../favorites/favorites_provider.dart';
import '../../trip/trip_controller.dart';
import '../../trip/trip_copilot_overlay.dart';
import '../../updates/app_update_provider.dart';
import '../providers/app_providers.dart';
import 'arrival_badge.dart';

class TransitBottomSheet extends ConsumerWidget {
  const TransitBottomSheet({
    super.key,
    this.isDesktopRail = false,
    required this.onSelectRoute,
    required this.onSelectStop,
    required this.onFocusStopOnMap,
    required this.onPlanRouteToStop,
    required this.onFocusCoordinates,
    required this.onOpenSettings,
  });

  final bool isDesktopRail;
  final ValueChanged<String> onSelectRoute;
  final ValueChanged<TransitStop> onSelectStop;
  final ValueChanged<TransitStop> onFocusStopOnMap;
  final ValueChanged<TransitStop> onPlanRouteToStop;
  final void Function(double lat, double lng) onFocusCoordinates;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final mapState = ref.watch(mapStateProvider);
    final palette = context.npColors;

    Widget buildBody(ScrollController? controller) {
      return Container(
        decoration: BoxDecoration(
          color: palette.sheetSurface,
          borderRadius: isDesktopRail
              ? BorderRadius.circular(AppSpacing.radiusSheet)
              : const BorderRadius.vertical(
                  top: Radius.circular(AppSpacing.radiusSheet),
                ),
          boxShadow: const [
            BoxShadow(
              color: Color(0x33000000),
              blurRadius: 24,
              offset: Offset(0, 6),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: isDesktopRail
              ? BorderRadius.circular(AppSpacing.radiusSheet)
              : const BorderRadius.vertical(
                  top: Radius.circular(AppSpacing.radiusSheet),
                ),
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 220),
            child: mapState.selectedRoute != null
                ? _RouteDetailSheetContent(
                    key: ValueKey('route-${mapState.selectedRoute!.summary.code}'),
                    scrollController: controller,
                    showDragHandle: !isDesktopRail,
                    route: mapState.selectedRoute!,
                    fleetStatus: mapState.fleetStatus ??
                        mapState.selectedRoute!.fleetStatus,
                    liveVehicles: mapState.liveVehicles,
                    directionFilter: mapState.directionFilter,
                    onDirectionChanged: (dir) => ref
                        .read(mapStateProvider.notifier)
                        .setDirectionFilter(dir),
                    onSelectRoute: onSelectRoute,
                    onRefreshRoute: () => ref
                        .read(mapStateProvider.notifier)
                        .selectRoute(mapState.selectedRoute!.summary.code),
                    onFocusCoordinates: onFocusCoordinates,
                    onCloseRoute: () => ref
                        .read(mapStateProvider.notifier)
                        .clearSelectedRoute(),
                  )
                : _NearbyStopSheetContent(
                    key: ValueKey('stop-${mapState.activeStop?.code ?? "none"}'),
                    scrollController: controller,
                    showDragHandle: !isDesktopRail,
                    activeStop: mapState.activeStop,
                    nearbyStops: mapState.nearbyStops,
                    onSelectRoute: onSelectRoute,
                    onSelectStop: onSelectStop,
                    onFocusStopOnMap: onFocusStopOnMap,
                    onPlanRouteToStop: onPlanRouteToStop,
                    onRefreshStop: () async {
                      final active = mapState.activeStop;
                      if (active != null) {
                        await ref
                            .read(mapStateProvider.notifier)
                            .selectStop(active);
                      } else {
                        await ref
                            .read(mapStateProvider.notifier)
                            .refreshNearbyStops();
                      }
                    },
                    onOpenSettings: onOpenSettings,
                  ),
          ),
        ),
      );
    }

    if (isDesktopRail) {
      return buildBody(null);
    }

    return DraggableScrollableSheet(
      initialChildSize: 0.25,
      minChildSize: 0.22,
      maxChildSize: 0.92,
      snap: true,
      snapSizes: const [0.25, 0.52, 0.92],
      builder: (context, scrollController) => buildBody(scrollController),
    );
  }
}

class _DragHandle extends StatelessWidget {
  const _DragHandle();

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        margin: const EdgeInsets.only(top: 12, bottom: 14),
        width: 38,
        height: 4,
        decoration: BoxDecoration(
          color: context.npColors.mutedText.withValues(alpha: 0.35),
          borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
        ),
      ),
    );
  }
}

class _NearbyStopSheetContent extends ConsumerWidget {
  const _NearbyStopSheetContent({
    super.key,
    required this.scrollController,
    required this.showDragHandle,
    required this.activeStop,
    required this.nearbyStops,
    required this.onSelectRoute,
    required this.onSelectStop,
    required this.onFocusStopOnMap,
    required this.onPlanRouteToStop,
    required this.onRefreshStop,
    required this.onOpenSettings,
  });

  final ScrollController? scrollController;
  final bool showDragHandle;
  final TransitStop? activeStop;
  final List<TransitStop> nearbyStops;
  final ValueChanged<String> onSelectRoute;
  final ValueChanged<TransitStop> onSelectStop;
  final ValueChanged<TransitStop> onFocusStopOnMap;
  final ValueChanged<TransitStop> onPlanRouteToStop;
  final Future<void> Function() onRefreshStop;
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.npColors;
    final favorites = ref.watch(favoritesProvider);
    final updateState = ref.watch(appUpdateProvider);

    final sortedArrivals = activeStop != null
        ? ([...activeStop!.routes]..sort((a, b) {
            if (a.isLive && !b.isLive) return -1;
            if (!a.isLive && b.isLive) return 1;
            if (a.isLive && b.isLive) {
              return (a.etaSeconds ?? 99999).compareTo(b.etaSeconds ?? 99999);
            }
            if (a.scheduledDepartureTime != null &&
                b.scheduledDepartureTime != null) {
              return a.scheduledDepartureTime!
                  .compareTo(b.scheduledDepartureTime!);
            }
            return a.shortNumber.compareTo(b.shortNumber);
          }))
        : const <StopRouteArrival>[];

    final isStopFav = activeStop != null &&
        favorites.any(
          (f) => f.kind == FavoriteKind.stop && f.refCode == activeStop!.code,
        );

    return ListView(
      controller: scrollController,
      padding: EdgeInsets.fromLTRB(18, showDragHandle ? 0 : 18, 18, 32),
      children: [
        if (showDragHandle) const _DragHandle(),
        if (activeStop == null) ...[
          const SizedBox(height: 8),
          Text(
            'Carregando radar de paradas...',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          const SizedBox(height: 6),
          Text(
            'Toque em qualquer pino no mapa ou busque uma linha no topo.',
            style: Theme.of(context)
                .textTheme
                .bodySmall
                ?.copyWith(color: palette.mutedText),
          ),
        ] else ...[
          Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: palette.transitBlueContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Icon(
                  Icons.directions_bus_filled_rounded,
                  color: palette.transitBlue,
                  size: 22,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      activeStop!.displayLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 2),
                    Text(
                      activeStop!.walkingDistanceMeters != null
                          ? '${activeStop!.name} · ${activeStop!.walkingDistanceMeters!.round()}m a pé'
                          : '${activeStop!.name} · ${activeStop!.address}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context)
                          .textTheme
                          .bodySmall
                          ?.copyWith(color: palette.mutedText),
                    ),
                  ],
                ),
              ),
              IconButton.filledTonal(
                tooltip: isStopFav ? 'Editar favorito' : 'Favoritar parada',
                style: IconButton.styleFrom(
                  backgroundColor: isStopFav
                      ? palette.amberContainer
                      : palette.cardSurface,
                ),
                icon: Icon(
                  isStopFav ? Icons.star_rounded : Icons.star_outline_rounded,
                  color: isStopFav ? palette.amber : null,
                ),
                onPressed: () {
                  showModalBottomSheet<void>(
                    context: context,
                    isScrollControlled: true,
                    backgroundColor: Colors.transparent,
                    builder: (_) => FavoriteEditorSheet(
                      kind: FavoriteKind.stop,
                      refCode: activeStop!.code,
                      defaultLabel: activeStop!.displayLabel,
                    ),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              StopPresenceBadge(waitingCount: activeStop!.waitingCount),
              ActionChip(
                avatar: Icon(
                  Icons.directions_rounded,
                  size: 15,
                  color: palette.liveGreen,
                ),
                label: const Text('Como chegar'),
                onPressed: () => onPlanRouteToStop(activeStop!),
              ),
              ActionChip(
                avatar: Icon(
                  Icons.my_location_rounded,
                  size: 15,
                  color: palette.transitBlue,
                ),
                label: const Text('Centralizar'),
                onPressed: () => onFocusStopOnMap(activeStop!),
              ),
              ActionChip(
                avatar: Icon(
                  Icons.refresh_rounded,
                  size: 15,
                  color: palette.mutedText,
                ),
                label: const Text('Atualizar'),
                onPressed: () async {
                  await onRefreshStop();
                  if (!context.mounted) return;
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Horários da parada atualizados.'),
                      duration: Duration(seconds: 2),
                    ),
                  );
                },
              ),
            ],
          ),
          const SizedBox(height: 16),
          Text(
            'PRÓXIMOS ÔNIBUS NESTA PARADA',
            style: Theme.of(context)
                .textTheme
                .labelSmall
                ?.copyWith(color: palette.mutedText),
          ),
          const SizedBox(height: 10),
          if (sortedArrivals.isEmpty)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: palette.cardSurface,
                borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
              ),
              child: const Text(
                'Nenhuma linha vinculada a esta parada ainda.',
              ),
            )
          else
            ...sortedArrivals.asMap().entries.map((entry) {
              final idx = entry.key;
              final arrival = entry.value;
              return Container(
                margin: const EdgeInsets.only(bottom: 10),
                decoration: BoxDecoration(
                  color: palette.cardSurface,
                  borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
                ),
                child: InkWell(
                  borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
                  onTap: () => onSelectRoute(arrival.routeCode),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 13,
                    ),
                    child: Row(
                      children: [
                        Container(
                          constraints: const BoxConstraints(minWidth: 52),
                          alignment: Alignment.center,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: palette.transitBlueContainer,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Text(
                            arrival.shortNumber,
                            style: Theme.of(context)
                                .textTheme
                                .labelLarge
                                ?.copyWith(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w800,
                                  color: palette.transitBlue,
                                ),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                arrival.routeName,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleSmall,
                              ),
                              const SizedBox(height: 2),
                              Text(
                                arrival.directionLabel ??
                                    (arrival.direction == 'inbound'
                                        ? '→ Volta · ${arrival.terminalName}'
                                        : '→ Ida · ${arrival.terminalName}'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(color: palette.mutedText),
                              ),
                              if (arrival.fleetStatus != null &&
                                  arrival.fleetStatus!.isOutOfService &&
                                  !arrival.isLive) ...[
                                const SizedBox(height: 4),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: palette.amberContainer,
                                    borderRadius: BorderRadius.circular(
                                      AppSpacing.radiusPill,
                                    ),
                                  ),
                                  child: Text(
                                    arrival.fleetStatus!.returnShortLabel !=
                                            null
                                        ? 'Encerrada · ${arrival.fleetStatus!.returnShortLabel}'
                                        : 'Fora de operação agora',
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w700,
                                      color: palette.amber,
                                    ),
                                  ),
                                ),
                              ],
                              if (arrival.occupancy != null ||
                                  arrival.acStatus != null) ...[
                                const SizedBox(height: 4),
                                _CommunityMetaRow(
                                  occupancy: arrival.occupancy,
                                  acStatus: arrival.acStatus,
                                  incident: arrival.incident,
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        ArrivalBadge(
                          etaSeconds: arrival.etaSeconds,
                          lastSeenAt: arrival.lastSeenAt,
                          scheduledTime: arrival.scheduledDepartureTime,
                          fallbackReturnTime:
                              arrival.fleetStatus?.nextDepartureLocal,
                          fallbackReturnDayLabel:
                              arrival.fleetStatus?.nextDepartureDayLabel,
                          source: arrival.source,
                        ),
                      ],
                    ),
                  ),
                ),
              )
                  .animate(delay: (idx * 35).ms)
                  .fadeIn(duration: 200.ms)
                  .slideY(begin: 0.06, end: 0, curve: Curves.easeOutCubic);
            }),
          if (nearbyStops.length > 1) ...[
            const SizedBox(height: 16),
            Text(
              'OUTRAS PARADAS PRÓXIMAS',
              style: Theme.of(context)
                  .textTheme
                  .labelSmall
                  ?.copyWith(color: palette.mutedText),
            ),
            const SizedBox(height: 8),
            ...nearbyStops
                .where((s) => s.code != activeStop!.code)
                .take(6)
                .map(
                  (stop) => ListTile(
                    contentPadding: const EdgeInsets.symmetric(horizontal: 6),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(14),
                    ),
                    leading: CircleAvatar(
                      radius: 16,
                      backgroundColor: palette.cardSurface,
                      child: const Icon(Icons.location_on_outlined, size: 17),
                    ),
                    title: Text(
                      stop.displayLabel,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                    trailing: Text(
                      stop.walkingDistanceMeters != null
                          ? '${stop.walkingDistanceMeters!.round()}m'
                          : '',
                      style: Theme.of(context)
                          .textTheme
                          .labelLarge
                          ?.copyWith(color: palette.mutedText),
                    ),
                    onTap: () => onSelectStop(stop),
                  ),
                ),
          ],
        ],
        const SizedBox(height: 18),
        InkWell(
          borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
          onTap: onOpenSettings,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: updateState.hasUpdate
                  ? palette.liveGreenContainer
                  : palette.cardSurface,
              borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
            ),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Icon(
                  updateState.hasUpdate
                      ? Icons.system_update_rounded
                      : Icons.info_outline_rounded,
                  size: 15,
                  color: updateState.hasUpdate
                      ? palette.liveGreen
                      : palette.mutedText,
                ),
                const SizedBox(width: 7),
                Flexible(
                  child: Text(
                    updateState.hasUpdate
                        ? 'NoPonto v${updateState.currentVersion} · Nova versão v${updateState.availableRelease!.version} disponível'
                        : 'NoPonto v${updateState.currentVersion} · Configurações e atualizações',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: updateState.hasUpdate
                          ? palette.liveGreen
                          : palette.mutedText,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _RouteDetailSheetContent extends ConsumerWidget {
  const _RouteDetailSheetContent({
    super.key,
    required this.scrollController,
    required this.showDragHandle,
    required this.route,
    required this.fleetStatus,
    required this.liveVehicles,
    required this.directionFilter,
    required this.onDirectionChanged,
    required this.onSelectRoute,
    required this.onRefreshRoute,
    required this.onFocusCoordinates,
    required this.onCloseRoute,
  });

  final ScrollController? scrollController;
  final bool showDragHandle;
  final TransitRouteDetails route;
  final FleetOperatingStatus? fleetStatus;
  final List<LiveVehicle> liveVehicles;
  final String directionFilter;
  final ValueChanged<String> onDirectionChanged;
  final ValueChanged<String> onSelectRoute;
  final VoidCallback onRefreshRoute;
  final void Function(double lat, double lng) onFocusCoordinates;
  final VoidCallback onCloseRoute;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = context.npColors;
    final favorites = ref.watch(favoritesProvider);
    final punctualityAsync =
        ref.watch(punctualityProvider(route.summary.code));

    final isRouteFav = favorites.any(
      (f) => f.kind == FavoriteKind.route && f.refCode == route.summary.code,
    );

    final filteredVehicles = directionFilter == 'all'
        ? liveVehicles
        : liveVehicles.where((v) => v.direction == directionFilter).toList();
    final filteredStops = directionFilter == 'all'
        ? route.stops
        : route.stops.where((s) => s.direction == directionFilter).toList();

    final outboundChipText = route.summary.outboundLabel != null
        ? '→ ${route.summary.outboundLabel}'
        : 'Ida';
    final inboundChipText = route.summary.inboundLabel != null
        ? '→ ${route.summary.inboundLabel}'
        : 'Volta';

    final now = DateTime.now();
    int? nextScheduleIndex;
    for (var i = 0; i < route.schedules.length; i++) {
      if (route.schedules[i].departureTime.toLocal().isAfter(now)) {
        nextScheduleIndex = i;
        break;
      }
    }

    return ListView(
      controller: scrollController,
      padding: EdgeInsets.fromLTRB(18, showDragHandle ? 0 : 18, 18, 36),
      children: [
        if (showDragHandle) const _DragHandle(),
        Row(
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 13, vertical: 8),
              decoration: BoxDecoration(
                color: palette.transitBlue,
                borderRadius: BorderRadius.circular(14),
              ),
              child: Text(
                route.summary.shortNumber,
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      color: Colors.white,
                      fontWeight: FontWeight.w800,
                    ),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    route.summary.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  Text(
                    route.summary.terminalName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: palette.mutedText),
                  ),
                ],
              ),
            ),
            IconButton.filledTonal(
              tooltip: 'Atualizar linha',
              style: IconButton.styleFrom(backgroundColor: palette.cardSurface),
              icon: const Icon(Icons.refresh_rounded, size: 19),
              onPressed: onRefreshRoute,
            ),
            const SizedBox(width: 4),
            IconButton.filledTonal(
              tooltip: isRouteFav ? 'Editar favorito' : 'Favoritar linha',
              style: IconButton.styleFrom(
                backgroundColor:
                    isRouteFav ? palette.amberContainer : palette.cardSurface,
              ),
              icon: Icon(
                isRouteFav ? Icons.star_rounded : Icons.star_outline_rounded,
                color: isRouteFav ? palette.amber : null,
              ),
              onPressed: () {
                showModalBottomSheet<void>(
                  context: context,
                  isScrollControlled: true,
                  backgroundColor: Colors.transparent,
                  builder: (_) => FavoriteEditorSheet(
                    kind: FavoriteKind.route,
                    refCode: route.summary.code,
                    defaultLabel: 'Linha ${route.summary.shortNumber}',
                  ),
                );
              },
            ),
            const SizedBox(width: 4),
            IconButton.filledTonal(
              style: IconButton.styleFrom(backgroundColor: palette.cardSurface),
              icon: const Icon(Icons.close_rounded, size: 20),
              onPressed: onCloseRoute,
            ),
          ],
        ),
        const SizedBox(height: 14),
        if (fleetStatus != null) ...[
          _FleetStatusBanner(
            status: fleetStatus!,
            currentRouteShortNumber: route.summary.shortNumber,
            onSelectNightRoute: onSelectRoute,
          ),
          const SizedBox(height: 14),
        ],
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              ChoiceChip(
                label: const Text('Todos'),
                selected: directionFilter == 'all',
                onSelected: (_) => onDirectionChanged('all'),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: Text(outboundChipText),
                selected: directionFilter == 'outbound',
                onSelected: (_) => onDirectionChanged('outbound'),
              ),
              const SizedBox(width: 8),
              ChoiceChip(
                label: Text(inboundChipText),
                selected: directionFilter == 'inbound',
                onSelected: (_) => onDirectionChanged('inbound'),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Text(
          'VEÍCULOS NO MAPA (${filteredVehicles.length})',
          style: Theme.of(context)
              .textTheme
              .labelSmall
              ?.copyWith(color: palette.mutedText),
        ),
        const SizedBox(height: 10),
        if (filteredVehicles.isEmpty)
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: palette.cardSurface,
              borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
            ),
            child: Text(
              fleetStatus != null && fleetStatus!.isOutOfService
                  ? fleetStatus!.returnShortLabel != null
                      ? 'Esta linha está fora do horário de operação da frota. ${fleetStatus!.returnShortLabel} (saída do terminal).'
                      : 'Esta linha está fora do horário de operação da frota agora.'
                  : 'Nenhum ônibus transmitindo GPS neste sentido agora. Veja os horários programados abaixo.',
              style: const TextStyle(fontSize: 13),
            ),
          )
        else
          ...filteredVehicles.map((v) {
            final nextEta =
                v.nextStopEtas.isNotEmpty ? v.nextStopEtas.first : null;
            final trafficText = switch (v.trafficCondition) {
              'heavy' => ' · Trânsito intenso',
              'moderate' => ' · Trânsito moderado',
              'free' => ' · Trânsito livre',
              _ => '',
            };
            final titleText = v.isCrowd
                ? 'Carro ${v.vehiclePrefix} · Passageiro a bordo'
                : v.isSimulated
                    ? (v.scheduledDepartureLabel != null
                        ? 'Saída ${v.scheduledDepartureLabel} · Simulação'
                        : 'Carro ${v.vehiclePrefix} · Simulação')
                    : 'Carro ${v.vehiclePrefix}';
            return Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: palette.cardSurface,
                borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: v.isSimulated
                              ? palette.cardSurfaceElevated
                              : palette.liveGreenContainer,
                          borderRadius: BorderRadius.circular(13),
                        ),
                        child: Icon(
                          v.isCrowd
                              ? Icons.sensors_rounded
                              : v.isSimulated
                                  ? Icons.science_outlined
                                  : Icons.directions_bus_rounded,
                          color: v.isSimulated
                              ? palette.mutedText
                              : palette.liveGreen,
                          size: 20,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              titleText,
                              style: Theme.of(context).textTheme.titleSmall,
                            ),
                            Text(
                              '${v.directionLabel ?? (v.direction == 'inbound' ? '→ Volta' : '→ Ida')} · ${v.speedKmh.round()} km/h$trafficText',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context)
                                  .textTheme
                                  .bodySmall
                                  ?.copyWith(color: palette.mutedText),
                            ),
                          ],
                        ),
                      ),
                      ArrivalBadge(
                        etaSeconds: nextEta?.etaSeconds,
                        lastSeenAt: v.lastSeenAt,
                        source: v.source,
                        compact: true,
                      ),
                    ],
                  ),
                  if (v.occupancy != null ||
                      v.acStatus != null ||
                      v.incident != null) ...[
                    const SizedBox(height: 10),
                    _CommunityMetaRow(
                      occupancy: v.occupancy,
                      acStatus: v.acStatus,
                      incident: v.incident,
                    ),
                  ],
                  const SizedBox(height: 12),
                  CommunityReportBar(
                    routeCode: route.summary.code,
                    vehiclePrefix: v.vehiclePrefix,
                    currentOccupancy: v.occupancy,
                    currentAcStatus: v.acStatus,
                    currentIncident: v.incident,
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: NoPontoColors.accentGreen,
                        foregroundColor: const Color(0xFF051B10),
                      ),
                      icon: const Icon(
                        Icons.directions_bus_filled_rounded,
                        size: 18,
                      ),
                      label: const Text('Embarquei neste ônibus'),
                      onPressed: () async {
                        final destStop = await showDestinationStopPicker(
                          context: context,
                          routeDetails: route,
                          vehicle: v,
                        );
                        if (destStop == null) return;
                        await ref
                            .read(tripControllerProvider.notifier)
                            .startTrip(
                              routeDetails: route,
                              vehicle: v,
                              destinationStop: destStop,
                            );
                      },
                    ),
                  ),
                ],
              ),
            );
          }),
        const SizedBox(height: 18),
        _PunctualityCard(punctualityAsync: punctualityAsync),
        const SizedBox(height: 22),
        Text(
          'LINHA DO TEMPO DE PARADAS (${filteredStops.length})',
          style: Theme.of(context)
              .textTheme
              .labelSmall
              ?.copyWith(color: palette.mutedText),
        ),
        const SizedBox(height: 4),
        Text(
          'Toque em uma parada para centralizá-la no mapa.',
          style: TextStyle(fontSize: 11.5, color: palette.mutedText),
        ),
        const SizedBox(height: 10),
        ...List.generate(
          filteredStops.length > 80 ? 80 : filteredStops.length,
          (idx) {
            final stop = filteredStops[idx];
            final prevDist =
                idx == 0 ? -1.0 : filteredStops[idx - 1].distanceMeters;
            final busesHere = filteredVehicles
                .where(
                  (v) =>
                      v.distMeters > prevDist &&
                      v.distMeters <= stop.distanceMeters,
                )
                .toList();

            return Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (busesHere.isNotEmpty)
                  ...busesHere.map(
                    (b) => Container(
                      margin: const EdgeInsets.only(left: 10, bottom: 6),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: b.isSimulated
                            ? palette.cardSurfaceElevated
                            : palette.liveGreenContainer,
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusPill),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.directions_bus_rounded,
                            size: 13,
                            color: b.isSimulated
                                ? palette.mutedText
                                : palette.liveGreen,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            b.isSimulated
                                ? '${b.vehiclePrefix} (Simulação) passando aqui'
                                : '${b.vehiclePrefix} · ${b.speedKmh.round()} km/h aqui',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: b.isSimulated
                                  ? palette.mutedText
                                  : palette.liveGreen,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: () => onFocusCoordinates(stop.lat, stop.lng),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      SizedBox(
                        width: 24,
                        child: Column(
                          children: [
                            Container(
                              width: 11,
                              height: 11,
                              margin: const EdgeInsets.only(top: 4),
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: stop.direction == 'inbound'
                                    ? palette.amber
                                    : palette.transitBlue,
                              ),
                            ),
                            if (idx < filteredStops.length - 1)
                              Container(
                                width: 2,
                                height: 32,
                                color: palette.subtleOutline,
                              ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Padding(
                          padding: const EdgeInsets.only(bottom: 10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      '${stop.stopSequence}. ${stop.displayLabel}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: Theme.of(context)
                                          .textTheme
                                          .titleSmall,
                                    ),
                                  ),
                                  if (fleetStatus?.nextDepartureAt != null &&
                                      stop.estimatedTravelSeconds != null) ...[
                                    const SizedBox(width: 8),
                                    Text(
                                      '~${DateFormat('HH:mm').format(fleetStatus!.nextDepartureAt!.add(Duration(seconds: stop.estimatedTravelSeconds!)).toLocal())}',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                        color: palette.transitBlue,
                                        fontFeatures: const [
                                          FontFeature.tabularFigures(),
                                        ],
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                              Text(
                                '${(stop.distanceMeters / 1000).toStringAsFixed(2)} km · ${stop.address}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(color: palette.mutedText),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            );
          },
        ),
        if (route.schedules.isNotEmpty) ...[
          const SizedBox(height: 18),
          Text(
            'SAÍDAS PROGRAMADAS DO TERMINAL (${route.schedules.length})',
            style: Theme.of(context)
                .textTheme
                .labelSmall
                ?.copyWith(color: palette.mutedText),
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: route.schedules.asMap().entries.map((entry) {
              final idx = entry.key;
              final sc = entry.value;
              final localDep = sc.departureTime.toLocal();
              final isNext = idx == nextScheduleIndex;
              final diffMins = localDep.difference(now).inMinutes;
              final formattedTime = DateFormat('HH:mm').format(localDep);

              return Chip(
                backgroundColor: isNext ? palette.liveGreenContainer : null,
                side: isNext
                    ? BorderSide(color: palette.liveGreen, width: 1.2)
                    : null,
                avatar: Icon(
                  isNext ? Icons.bolt_rounded : Icons.schedule_rounded,
                  size: 15,
                  color: isNext ? palette.liveGreen : null,
                ),
                label: Text(
                  isNext
                      ? '$formattedTime · em ${FreshnessHelper.formatDurationCompact(diffMins)}'
                      : formattedTime,
                  style: TextStyle(
                    fontWeight: isNext ? FontWeight.w800 : FontWeight.w600,
                    color: isNext ? palette.liveGreen : null,
                  ),
                ),
              );
            }).toList(),
          ),
        ],
      ],
    );
  }
}

class _FleetStatusBanner extends StatelessWidget {
  const _FleetStatusBanner({
    required this.status,
    required this.currentRouteShortNumber,
    required this.onSelectNightRoute,
  });

  final FleetOperatingStatus status;
  final String currentRouteShortNumber;
  final ValueChanged<String> onSelectNightRoute;

  @override
  Widget build(BuildContext context) {
    final palette = context.npColors;
    final isOut = status.isOutOfService;
    final isNight = status.isNightService;
    final nowHour = DateTime.now().hour;
    final showNightRouteSuggestion = isOut &&
        !currentRouteShortNumber.toUpperCase().startsWith('T') &&
        (nowHour >= 22 || nowHour < 5);

    if (!isOut) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
        decoration: BoxDecoration(
          color: isNight
              ? palette.transitBlueContainer
              : palette.liveGreenContainer,
          borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
        ),
        child: Row(
          children: [
            Icon(
              isNight
                  ? Icons.nights_stay_rounded
                  : Icons.check_circle_rounded,
              size: 19,
              color: isNight ? palette.transitBlue : palette.liveGreen,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    status.message,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                      color: isNight ? palette.transitBlue : palette.liveGreen,
                    ),
                  ),
                  Text(
                    '${status.sourceLabel}${status.nextDepartureLocal != null ? ' · Próxima saída às ${status.nextDepartureLocal}' : ''}',
                    style: TextStyle(
                      fontSize: 11,
                      color: palette.mutedText,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(15),
      decoration: BoxDecoration(
        color: palette.amberContainer,
        borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 36,
                height: 36,
                decoration: BoxDecoration(
                  color: palette.amber.withValues(alpha: 0.18),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  status.isStartingSoon
                      ? Icons.schedule_rounded
                      : Icons.bedtime_rounded,
                  size: 20,
                  color: palette.amber,
                ),
              ),
              const SizedBox(width: 11),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      status.isStartingSoon
                          ? 'Iniciando operação em breve'
                          : 'Linha fora de operação agora',
                      style: TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w800,
                        color: palette.amber,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      status.message,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Icon(
                Icons.info_outline_rounded,
                size: 13,
                color: palette.mutedText,
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  '${status.sourceLabel} · Grade normal: ${status.firstDeparture} às ${status.lastDeparture}',
                  style: TextStyle(
                    fontSize: 11,
                    color: palette.mutedText,
                  ),
                ),
              ),
            ],
          ),
          if (showNightRouteSuggestion) ...[
            const SizedBox(height: 10),
            Text(
              'Na madrugada, confira as linhas noturnas Tetéu (SEMOB-JP):',
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: Theme.of(context).colorScheme.onSurface,
              ),
            ),
            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                ActionChip(
                  avatar: const Icon(Icons.nights_stay_rounded, size: 14),
                  label: const Text('T001 Zona Sul'),
                  onPressed: () => onSelectNightRoute('T001'),
                ),
                ActionChip(
                  avatar: const Icon(Icons.nights_stay_rounded, size: 14),
                  label: const Text('T002 Zona Oeste'),
                  onPressed: () => onSelectNightRoute('T002'),
                ),
                ActionChip(
                  avatar: const Icon(Icons.nights_stay_rounded, size: 14),
                  label: const Text('T003 Cristo'),
                  onPressed: () => onSelectNightRoute('T003'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _CommunityMetaRow extends StatelessWidget {
  const _CommunityMetaRow({
    this.occupancy,
    this.acStatus,
    this.incident,
  });

  final String? occupancy;
  final String? acStatus;
  final String? incident;

  @override
  Widget build(BuildContext context) {
    final palette = context.npColors;
    final badges = <(IconData, Color, String)>[];
    if (occupancy == 'empty') {
      badges.add((Icons.event_seat_rounded, palette.liveGreen, 'Vazio'));
    }
    if (occupancy == 'moderate') {
      badges.add((Icons.group_rounded, palette.amber, 'Moderado'));
    }
    if (occupancy == 'full') {
      badges.add((Icons.groups_rounded, NoPontoColors.accentCoral, 'Lotado'));
    }
    if (acStatus == 'cold') {
      badges.add((Icons.ac_unit_rounded, palette.transitBlue, 'Ar gelando'));
    }
    if (acStatus == 'broken') {
      badges.add(
        (Icons.thermostat_rounded, NoPontoColors.accentCoral, 'Sem ar'),
      );
    }
    if (incident == 'broken_down') {
      badges.add((Icons.build_rounded, palette.amber, 'Quebrou'));
    }
    if (incident == 'skipped_stop') {
      badges.add(
        (Icons.fast_forward_rounded, NoPontoColors.accentCoral, 'Pulou parada'),
      );
    }

    if (badges.isEmpty) return const SizedBox.shrink();

    return Wrap(
      spacing: 10,
      runSpacing: 4,
      children: badges
          .map(
            (b) => Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(b.$1, size: 13, color: b.$2),
                const SizedBox(width: 4),
                Text(
                  b.$3,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          )
          .toList(),
    );
  }
}

class _PunctualityCard extends StatelessWidget {
  const _PunctualityCard({required this.punctualityAsync});

  final AsyncValue<PunctualityStats?> punctualityAsync;

  @override
  Widget build(BuildContext context) {
    final palette = context.npColors;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: palette.cardSurface,
        borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: palette.transitBlueContainer,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.insights_rounded,
                  size: 18,
                  color: palette.transitBlue,
                ),
              ),
              const SizedBox(width: 10),
              Text(
                'Raio-X de Pontualidade',
                style: Theme.of(context).textTheme.titleSmall,
              ),
            ],
          ),
          const SizedBox(height: 10),
          punctualityAsync.when(
            loading: () => Text(
              'Carregando histórico real da linha...',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            error: (_, __) => Text(
              'Histórico indisponível offline.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            data: (stats) {
              if (stats == null) {
                return Text(
                  'Histórico indisponível offline.',
                  style: Theme.of(context).textTheme.bodySmall,
                );
              }
              if (!stats.ready) {
                return Text(
                  'Coletando dados reais (${stats.sampleDays} de ${stats.requiredDays} dias necessários). Passagens simuladas nunca entram nesta estatística.',
                  style: Theme.of(context)
                      .textTheme
                      .bodySmall
                      ?.copyWith(color: palette.mutedText),
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  ...stats.insights.map(
                    (line) => Padding(
                      padding: const EdgeInsets.only(bottom: 4),
                      child: Text(
                        '• $line',
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'Base: ${stats.samples} passagens reais em ${stats.sampleDays} dias.',
                    style: Theme.of(context)
                        .textTheme
                        .bodySmall
                        ?.copyWith(color: palette.mutedText),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }
}
