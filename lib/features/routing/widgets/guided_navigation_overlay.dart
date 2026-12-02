import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/freshness_helper.dart';
import '../../../core/utils/polyline_interpolator.dart';
import '../../../data/models/planned_route.dart';
import '../../map/providers/app_providers.dart';
import '../../settings/app_preferences_provider.dart';
import '../../trip/alighting_alarm_service.dart';
import '../approaching_bus_evaluator.dart';
import '../routing_provider.dart';

class GuidedNavigationOverlay extends ConsumerWidget {
  const GuidedNavigationOverlay({
    super.key,
    this.onFocusVehicle,
  });

  final void Function(double lat, double lng, String? vehiclePrefix)?
      onFocusVehicle;

  String _formatDistance(double meters) {
    if (meters >= 1000) {
      return '${(meters / 1000).toStringAsFixed(1).replaceAll('.', ',')} km';
    }
    return '${meters.round()} m';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final routing = ref.watch(routingProvider);
    final itinerary = routing.selectedItinerary;
    final leg = routing.activeGuidedLeg;
    if (!routing.isNavigating || itinerary == null || leg == null) {
      return const SizedBox.shrink();
    }

    final np = context.npColors;
    final totalSteps = itinerary.legs.length;
    final stepNum = routing.activeLegIndex + 1;
    final isLastStep = stepNum >= totalSteps;
    final mapState = ref.watch(mapStateProvider);
    final alarmStops = ref.watch(
      appPreferencesProvider.select((p) => p.alightingAlarmStops),
    );

    if (routing.isWaitingAtStop) {
      return _WaitingAtStopCard(
        routing: routing,
        itinerary: itinerary,
        leg: leg,
        stepNum: stepNum,
        totalSteps: totalSteps,
        formatDistance: _formatDistance,
        onFocusVehicle: onFocusVehicle,
      );
    }

    int? liveStopsRemaining;
    if (leg.isTransit &&
        leg.alightStop != null &&
        mapState.liveVehicles.isNotEmpty) {
      final targetPrefix = routing.boardedVehiclePrefix ?? leg.vehiclePrefix;
      final bus = mapState.liveVehicles.firstWhere(
        (v) => targetPrefix != null && v.vehiclePrefix == targetPrefix,
        orElse: () => mapState.liveVehicles.first,
      );
      final remMeters = (leg.alightStop!.distanceMeters - bus.distMeters)
          .clamp(0.0, 99999.0);
      liveStopsRemaining = (remMeters / 350).ceil();
    }

    final IconData stepIcon;
    final Color stepColor;
    final Color stepContainer;
    final String title;
    final String subtitle;

    double? liveWalkMeters;
    bool arrivedAtWalkTarget = false;
    if (leg.isWalk && mapState.hasLiveGpsFix && leg.polyline.isNotEmpty) {
      final targetPt = leg.polyline.last;
      if (targetPt.length >= 2) {
        final dist = PolylineInterpolator.haversineMeters(
          mapState.userLat,
          mapState.userLng,
          targetPt[1],
          targetPt[0],
        );
        if (dist <= 5000) {
          liveWalkMeters = dist;
          arrivedAtWalkTarget = dist <= 45;
        }
      }
    }

    if (leg.isWalk) {
      stepIcon = arrivedAtWalkTarget
          ? Icons.check_circle_rounded
          : Icons.directions_walk_rounded;
      stepColor = arrivedAtWalkTarget ? np.liveGreen : np.transitBlue;
      stepContainer =
          arrivedAtWalkTarget ? np.liveGreenContainer : np.transitBlueContainer;
      title = arrivedAtWalkTarget
          ? (isLastStep
              ? 'Você chegou ao destino!'
              : 'Você chegou em ${leg.toLabel ?? "sua parada"}!')
          : (isLastStep
              ? 'Caminhe até ${leg.toLabel ?? "o destino"}'
              : 'Caminhe até ${leg.toLabel ?? "a parada"}');
      if (liveWalkMeters != null) {
        final walkMins = (liveWalkMeters / 75).ceil().clamp(1, 99);
        subtitle = arrivedAtWalkTarget
            ? (isLastStep
                ? 'Toque abaixo para concluir sua viagem.'
                : 'Toque em "Cheguei na parada" para ver o ônibus se aproximando ao vivo.')
            : 'Faltam ${_formatDistance(liveWalkMeters)} (~$walkMins min) até ${leg.toLabel ?? "o ponto"}';
      } else {
        subtitle = leg.instruction ??
            'Ande ${leg.distanceMeters}m (~${leg.durationMinutes} min)';
      }
    } else {
      stepIcon = Icons.directions_bus_rounded;
      stepColor = np.liveGreen;
      stepContainer = np.liveGreenContainer;
      final alightClock = leg.estimatedAlightTime != null
          ? DateFormat('HH:mm').format(leg.estimatedAlightTime!.toLocal())
          : '--:--';
      final carText = routing.boardedVehiclePrefix != null
          ? ' · Carro ${routing.boardedVehiclePrefix}'
          : '';
      title =
          'A bordo da Linha ${leg.shortNumber}$carText · Desça em ${leg.alightStop?.displayLabel ?? "parada"}';
      final stopsText = alarmStops == 1 ? '1 parada' : '$alarmStops paradas';
      subtitle = liveStopsRemaining != null
          ? 'Faltam ~$liveStopsRemaining parada(s) · Alarme avisa $stopsText antes · Previsão $alightClock'
          : '${leg.stopsCount} paradas (~${leg.durationMinutes} min) até ${leg.alightStop?.displayLabel ?? "seu ponto"} · Previsão $alightClock';
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 18),
      child: Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(
          color: np.sheetSurface,
          borderRadius: BorderRadius.circular(AppSpacing.radiusSheet),
          boxShadow: const [
            BoxShadow(
              color: Color(0x40000000),
              blurRadius: 24,
              offset: Offset(0, 8),
            ),
          ],
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: double.infinity,
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: stepContainer,
                      borderRadius:
                          BorderRadius.circular(AppSpacing.radiusPill),
                    ),
                    child: Text(
                      leg.isTransit
                          ? 'EMBARCADO · ETAPA $stepNum DE $totalSteps'
                          : 'ETAPA $stepNum DE $totalSteps',
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.7,
                        color: stepColor,
                      ),
                    ),
                  ),
                  Text(
                    'Chegada ${DateFormat('HH:mm').format(itinerary.estimatedArrivalTime.toLocal())}',
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: np.mutedText,
                      fontFeatures: const [FontFeature.tabularFigures()],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            _SegmentedStepBar(
              totalSteps: totalSteps,
              activeIndex: routing.activeLegIndex,
              activeColor: stepColor,
            ),
            const SizedBox(height: 14),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 44,
                  height: 44,
                  decoration: BoxDecoration(
                    color: stepContainer,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: Icon(stepIcon, color: stepColor, size: 24),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: Theme.of(context).textTheme.titleSmall?.copyWith(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        subtitle,
                        style: TextStyle(
                          fontSize: 12.5,
                          color: np.mutedText,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (leg.isTransit) ...[
              const SizedBox(height: 10),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: np.amberContainer,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.notifications_active_rounded,
                      size: 16,
                      color: np.amber,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Alerta vibratório/sonoro armado ${alarmStops == 1 ? '1 parada' : '$alarmStops paradas'} antes de ${leg.alightStop?.displayLabel ?? "seu ponto"}.',
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: np.amber,
                        ),
                      ),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () {
                        AlightingAlarmService().triggerAlightingAlarm(
                          destinationName:
                              leg.alightStop?.displayLabel ?? 'seu ponto',
                          routeShortNumber: leg.shortNumber ?? '',
                          stopsRemaining: liveStopsRemaining ?? alarmStops,
                          remainingMeters: alarmStops * 200.0,
                        );
                      },
                      child: const Text('Testar'),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 14),
            Row(
              children: [
                if (routing.activeLegIndex > 0 || routing.isOnBoardGuidedBus)
                  IconButton.filledTonal(
                    style: IconButton.styleFrom(
                      backgroundColor: np.cardSurface,
                    ),
                    icon: const Icon(Icons.arrow_back_rounded, size: 19),
                    onPressed: () =>
                        ref.read(routingProvider.notifier).prevGuidedStep(),
                  ),
                if (routing.activeLegIndex > 0 || routing.isOnBoardGuidedBus)
                  const SizedBox(width: 8),
                Expanded(
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: isLastStep
                          ? NoPontoColors.accentGreen
                          : np.transitBlue,
                      foregroundColor:
                          isLastStep ? const Color(0xFF051B10) : Colors.white,
                    ),
                    icon: Icon(
                      isLastStep
                          ? Icons.flag_rounded
                          : Icons.arrow_forward_rounded,
                      size: 18,
                    ),
                    label: Text(
                      isLastStep
                          ? 'Cheguei ao destino'
                          : leg.isWalk
                              ? 'Cheguei na parada'
                              : 'Desci do ônibus',
                      style: const TextStyle(fontWeight: FontWeight.w800),
                    ),
                    onPressed: () =>
                        ref.read(routingProvider.notifier).nextGuidedStep(),
                  ),
                ),
                const SizedBox(width: 8),
                TextButton(
                  onPressed: () => ref
                      .read(routingProvider.notifier)
                      .stopGuidedNavigation(),
                  child: const Text('Sair'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _WaitingAtStopCard extends ConsumerWidget {
  const _WaitingAtStopCard({
    required this.routing,
    required this.itinerary,
    required this.leg,
    required this.stepNum,
    required this.totalSteps,
    required this.formatDistance,
    this.onFocusVehicle,
  });

  final RoutingUiState routing;
  final PlannedItinerary itinerary;
  final RouteLeg leg;
  final int stepNum;
  final int totalSteps;
  final String Function(double meters) formatDistance;
  final void Function(double lat, double lng, String? vehiclePrefix)?
      onFocusVehicle;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final np = context.npColors;
    final approach = routing.approachingBus;
    final vehicle = approach.vehicle;
    final stopName = leg.boardStop?.displayLabel ?? 'sua parada';
    final boardClock = leg.estimatedBoardTime != null
        ? DateFormat('HH:mm').format(leg.estimatedBoardTime!.toLocal())
        : '--:--';

    final Color accentColor;
    final Color accentContainer;
    final String statusHeadline;
    final String statusSubtitle;
    final IconData statusIcon;

    switch (approach.stage) {
      case BusApproachStage.arrived:
        accentColor = np.liveGreen;
        accentContainer = np.liveGreenContainer;
        statusIcon = Icons.notifications_active_rounded;
        statusHeadline = 'Ônibus chegou! Você já embarcou?';
        statusSubtitle =
            'Linha ${leg.shortNumber}${vehicle != null ? ' (Carro ${vehicle.vehiclePrefix})' : ''} está em $stopName.';
      case BusApproachStage.approaching:
        accentColor = np.amber;
        accentContainer = np.amberContainer;
        statusIcon = Icons.directions_bus_filled_rounded;
        statusHeadline = 'Ônibus se aproximando! Prepare-se';
        final etaLabel = approach.etaSeconds != null
            ? FreshnessHelper.formatEtaMinutes(approach.etaSeconds)
            : 'em breve';
        final distLabel = approach.remainingMeters != null
            ? ' · ${formatDistance(approach.remainingMeters!)}'
            : '';
        statusSubtitle =
            'Linha ${leg.shortNumber} chega $etaLabel$distLabel em $stopName.';
      case BusApproachStage.enRoute:
        accentColor = np.transitBlue;
        accentContainer = np.transitBlueContainer;
        statusIcon = Icons.directions_bus_rounded;
        final etaLabel = approach.etaSeconds != null
            ? FreshnessHelper.formatEtaMinutes(approach.etaSeconds)
            : 'em rota';
        statusHeadline = 'Ônibus a caminho · $etaLabel';
        final distLabel = approach.remainingMeters != null
            ? formatDistance(approach.remainingMeters!)
            : '';
        final stopsLabel =
            approach.stopsAway != null && approach.stopsAway! > 0
                ? ' · ~${approach.stopsAway} parada(s)'
                : '';
        statusSubtitle =
            'Linha ${leg.shortNumber}${vehicle != null ? ' (Carro ${vehicle.vehiclePrefix})' : ''} · $distLabel$stopsLabel até $stopName.';
      case BusApproachStage.searching:
        accentColor = np.transitBlue;
        accentContainer = np.transitBlueContainer;
        statusIcon = Icons.radar_rounded;
        statusHeadline = 'Aguardando Linha ${leg.shortNumber} na parada';
        statusSubtitle =
            'Acompanhando GPS em tempo real em $stopName · Previsão ~$boardClock.';
    }

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (approach.stage == BusApproachStage.arrived ||
              approach.stage == BusApproachStage.approaching)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 13),
              decoration: BoxDecoration(
                color: approach.stage == BusApproachStage.arrived
                    ? NoPontoColors.accentGreen
                    : NoPontoColors.accentAmber,
                borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x40000000),
                    blurRadius: 16,
                    offset: Offset(0, 6),
                  ),
                ],
              ),
              child: Row(
                children: [
                  Icon(
                    statusIcon,
                    color: Colors.black,
                    size: 22,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          approach.stage == BusApproachStage.arrived
                              ? 'Ônibus chegou na parada!'
                              : 'Ônibus quase chegando — prepare-se!',
                          style: const TextStyle(
                            color: Colors.black,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        Text(
                          approach.stage == BusApproachStage.arrived
                              ? 'Você já embarcou na Linha ${leg.shortNumber}? Toque abaixo para começar.'
                              : 'Fique visível em $stopName para dar sinal.',
                          style: const TextStyle(
                            color: Color(0xDD000000),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          Container(
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: np.sheetSurface,
              borderRadius: BorderRadius.circular(AppSpacing.radiusSheet),
              boxShadow: const [
                BoxShadow(
                  color: Color(0x40000000),
                  blurRadius: 24,
                  offset: Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: double.infinity,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: accentContainer,
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusPill),
                        ),
                        child: Text(
                          'NA PARADA · ETAPA $stepNum DE $totalSteps',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.7,
                            color: accentColor,
                          ),
                        ),
                      ),
                      if (vehicle != null)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: np.liveGreenContainer,
                            borderRadius:
                                BorderRadius.circular(AppSpacing.radiusPill),
                          ),
                          child: Text(
                            '● Ao vivo · ${vehicle.speedKmh.round()} km/h',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: np.liveGreen,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        )
                      else
                        Text(
                          'Chegada ${DateFormat('HH:mm').format(itinerary.estimatedArrivalTime.toLocal())}',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: np.mutedText,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 12),
                _SegmentedStepBar(
                  totalSteps: totalSteps,
                  activeIndex: routing.activeLegIndex,
                  activeColor: accentColor,
                ),
                const SizedBox(height: 14),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: accentContainer,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(statusIcon, color: accentColor, size: 24),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            statusHeadline,
                            style: Theme.of(context)
                                .textTheme
                                .titleSmall
                                ?.copyWith(
                                  fontSize: 15,
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            statusSubtitle,
                            style: TextStyle(
                              fontSize: 12.5,
                              color: np.mutedText,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: np.cardSurface,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.directions_bus_rounded,
                            size: 16,
                            color: accentColor,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: ClipRRect(
                              borderRadius:
                                  BorderRadius.circular(AppSpacing.radiusPill),
                              child: LinearProgressIndicator(
                                value: approach.hasLiveVehicle
                                    ? approach.progress
                                    : null,
                                minHeight: 7,
                                backgroundColor: np.cardSurfaceElevated,
                                valueColor:
                                    AlwaysStoppedAnimation<Color>(accentColor),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Icon(
                            Icons.location_on_rounded,
                            size: 16,
                            color: np.liveGreen,
                          ),
                        ],
                      ),
                      if (vehicle != null) ...[
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                'Carro ${vehicle.vehiclePrefix} → $stopName',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: np.mutedText,
                                ),
                              ),
                            ),
                            if (onFocusVehicle != null)
                              TextButton.icon(
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                ),
                                onPressed: () => onFocusVehicle!(
                                  vehicle.lat,
                                  vehicle.lng,
                                  vehicle.vehiclePrefix,
                                ),
                                icon: const Icon(
                                  Icons.my_location_rounded,
                                  size: 14,
                                ),
                                label: const Text(
                                  'Ver ônibus',
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    if (routing.activeLegIndex > 0)
                      IconButton.filledTonal(
                        style: IconButton.styleFrom(
                          backgroundColor: np.cardSurface,
                        ),
                        icon: const Icon(Icons.arrow_back_rounded, size: 19),
                        onPressed: () =>
                            ref.read(routingProvider.notifier).prevGuidedStep(),
                      ),
                    if (routing.activeLegIndex > 0) const SizedBox(width: 8),
                    Expanded(
                      child: FilledButton.icon(
                        style: FilledButton.styleFrom(
                          backgroundColor: NoPontoColors.accentGreen,
                          foregroundColor: const Color(0xFF051B10),
                          padding: const EdgeInsets.symmetric(vertical: 13),
                        ),
                        icon: const Icon(
                          Icons.directions_bus_filled_rounded,
                          size: 18,
                        ),
                        label: Text(
                          approach.stage == BusApproachStage.arrived
                              ? 'Sim, começar embarque'
                              : 'Começar embarque',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontWeight: FontWeight.w800),
                        ),
                        onPressed: () => ref
                            .read(routingProvider.notifier)
                            .confirmBoarding(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: () => ref
                          .read(routingProvider.notifier)
                          .stopGuidedNavigation(),
                      child: const Text('Sair'),
                    ),
                  ],
                ),
                if (approach.stage == BusApproachStage.arrived &&
                    vehicle != null) ...[
                  const SizedBox(height: 4),
                  Center(
                    child: TextButton(
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: () => ref
                          .read(routingProvider.notifier)
                          .skipCurrentVehicle(),
                      child: Text(
                        'Perdi este ônibus · Aguardar próximo',
                        style: TextStyle(
                          fontSize: 12,
                          color: np.mutedText,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SegmentedStepBar extends StatelessWidget {
  const _SegmentedStepBar({
    required this.totalSteps,
    required this.activeIndex,
    required this.activeColor,
  });

  final int totalSteps;
  final int activeIndex;
  final Color activeColor;

  @override
  Widget build(BuildContext context) {
    final np = context.npColors;
    return Row(
      children: List.generate(totalSteps, (i) {
        final done = i < activeIndex;
        final current = i == activeIndex;
        return Expanded(
          child: Container(
            height: 5,
            margin: EdgeInsets.only(right: i == totalSteps - 1 ? 0 : 6),
            decoration: BoxDecoration(
              color: done
                  ? np.liveGreen
                  : current
                      ? activeColor
                      : np.cardSurfaceElevated,
              borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
            ),
          ),
        );
      }),
    );
  }
}
