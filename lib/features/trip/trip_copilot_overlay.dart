import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../data/models/live_vehicle.dart';
import '../../data/models/transit_route.dart';
import '../community/report_bar.dart';
import '../map/providers/app_providers.dart';
import '../settings/app_preferences_provider.dart';
import 'trip_controller.dart';

Future<OrderedRouteStop?> showDestinationStopPicker({
  required BuildContext context,
  required TransitRouteDetails routeDetails,
  required LiveVehicle vehicle,
}) {
  final upcomingStops = routeDetails.stops
      .where((s) => s.distanceMeters > vehicle.distMeters)
      .toList();
  final choices = upcomingStops.isNotEmpty ? upcomingStops : routeDetails.stops;

  return showModalBottomSheet<OrderedRouteStop>(
    context: context,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    builder: (ctx) {
      final np = ctx.npColors;
      final cs = Theme.of(ctx).colorScheme;
      final screenWidth = MediaQuery.of(ctx).size.width;
      return Center(
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: screenWidth >= 760 ? 520 : double.infinity,
          ),
          child: Container(
            height: MediaQuery.of(ctx).size.height * 0.72,
            decoration: BoxDecoration(
              color: np.sheetSurface,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(AppSpacing.radiusSheet),
              ),
            ),
            child: Column(
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: cs.onSurface.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 14, 20, 12),
                  child: Row(
                    children: [
                      Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: np.liveGreenContainer,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(
                          Icons.notifications_active_rounded,
                          color: np.liveGreen,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Onde você vai descer?',
                              style: TextStyle(
                                fontSize: 17,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            Consumer(
                              builder: (_, ref, __) {
                                final alarmStops = ref.watch(
                                  appPreferencesProvider
                                      .select((p) => p.alightingAlarmStops),
                                );
                                final distMeters = alarmStops * 200;
                                final stopsLabel = alarmStops == 1
                                    ? '1 parada'
                                    : '$alarmStops paradas';
                                return Text(
                                  'Modo Soneca avisa $stopsLabel (ou ${distMeters}m) antes do ponto.',
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: np.mutedText,
                                  ),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: ListView.separated(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                    itemCount: choices.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 8),
                    itemBuilder: (_, index) {
                      final stop = choices[index];
                      final remMeters = (stop.distanceMeters -
                              vehicle.distMeters)
                          .clamp(0, 99999);
                      return Material(
                        color: np.cardSurface,
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusCard),
                        child: InkWell(
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusCard),
                          onTap: () => Navigator.of(ctx).pop(stop),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 12,
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 30,
                                  height: 30,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: np.liveGreenContainer,
                                    shape: BoxShape.circle,
                                  ),
                                  child: Text(
                                    '${index + 1}',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: np.liveGreen,
                                      fontFeatures: const [
                                        FontFeature.tabularFigures(),
                                      ],
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        stop.displayLabel,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                          fontSize: 14,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        '${stop.address} · ${(remMeters / 1000).toStringAsFixed(1)} km à frente',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: TextStyle(
                                          fontSize: 11.5,
                                          color: np.mutedText,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    },
  );
}

class TripCopilotOverlay extends ConsumerWidget {
  const TripCopilotOverlay({super.key});

  String _formatCountdown(Duration d) {
    final hours = d.inHours;
    final mins = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final secs = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return hours > 0 ? '${hours}h ${mins}m ${secs}s' : '$mins:$secs';
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final trip = ref.watch(tripControllerProvider);
    if (trip == null) return const SizedBox.shrink();

    final now = ref.watch(liveClockProvider).valueOrNull ?? DateTime.now();
    final remainingInteg = trip.remainingIntegration(now);
    final np = context.npColors;
    final arrivalTime = trip.etaSeconds != null
        ? DateFormat('HH:mm')
            .format(now.add(Duration(seconds: trip.etaSeconds!)))
        : '--:--';

    return Padding(
      padding: const EdgeInsets.fromLTRB(14, 0, 14, 18),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (trip.showAlarmBanner)
            Container(
              width: double.infinity,
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: NoPontoColors.accentAmber,
                borderRadius: BorderRadius.circular(AppSpacing.radiusSheet),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x55FFC043),
                    blurRadius: 20,
                    offset: Offset(0, 8),
                  ),
                ],
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(
                        Icons.notifications_active_rounded,
                        color: Colors.black,
                        size: 24,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Hora de descer em ${trip.destinationStopName}!',
                          style: const TextStyle(
                            color: Colors.black,
                            fontWeight: FontWeight.w800,
                            fontSize: 15,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: Colors.black,
                        foregroundColor: Colors.white,
                        shape: const StadiumBorder(),
                      ),
                      onPressed: () => ref
                          .read(tripControllerProvider.notifier)
                          .dismissAlarm(),
                      child: const Text(
                        'Acordei / Já vou descer',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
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
                  color: Color(0x38000000),
                  blurRadius: 24,
                  offset: Offset(0, 8),
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: np.liveGreen,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        trip.routeShortNumber,
                        style: const TextStyle(
                          color: Colors.black,
                          fontWeight: FontWeight.w900,
                          fontSize: 13,
                          fontFeatures: [FontFeature.tabularFigures()],
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            trip.isCompleted
                                ? 'Você chegou ao destino!'
                                : 'Descida: ${trip.destinationStopName}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.w800,
                              fontSize: 14.5,
                            ),
                          ),
                          const SizedBox(height: 1),
                          Text(
                            'Carro ${trip.vehiclePrefix} · Chegada prevista $arrivalTime',
                            style: TextStyle(
                              fontSize: 11.5,
                              color: np.mutedText,
                              fontFeatures: const [
                                FontFeature.tabularFigures(),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 11,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: remainingInteg.inMinutes <= 15
                            ? np.amberContainer
                            : np.transitBlueContainer,
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusChip),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.timer_rounded,
                                size: 12.5,
                                color: remainingInteg.inMinutes <= 15
                                    ? np.amber
                                    : np.transitBlue,
                              ),
                              const SizedBox(width: 4),
                              Text(
                                _formatCountdown(remainingInteg),
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w800,
                                  color: remainingInteg.inMinutes <= 15
                                      ? np.amber
                                      : np.transitBlue,
                                  fontFeatures: const [
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          Text(
                            trip.integrationCardName,
                            style: TextStyle(
                              fontSize: 9.5,
                              color: np.mutedText,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),

                const SizedBox(height: 14),

                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: np.cardSurface,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
                  ),
                  child: Column(
                    children: [
                      Row(
                        children: [
                          Text(
                            trip.stopsRemaining != null
                                ? 'Faltam ${trip.stopsRemaining} parada(s)'
                                : 'Calculando progresso...',
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w700,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                          const Spacer(),
                          if (trip.remainingMeters != null)
                            Text(
                              trip.remainingMeters! >= 1000
                                  ? '${(trip.remainingMeters! / 1000).toStringAsFixed(1)} km'
                                  : '${trip.remainingMeters!.round()} m',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: np.mutedText,
                                fontFeatures: const [
                                  FontFeature.tabularFigures(),
                                ],
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      ClipRRect(
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusPill),
                        child: LinearProgressIndicator(
                          value: trip.progress,
                          minHeight: 8,
                          backgroundColor: np.cardSurfaceElevated,
                          valueColor:
                              AlwaysStoppedAnimation<Color>(np.liveGreen),
                        ),
                      ),
                    ],
                  ),
                ),

                const SizedBox(height: 12),

                CommunityReportBar(
                  routeCode: trip.routeCode,
                  vehiclePrefix: trip.vehiclePrefix,
                  currentOccupancy: trip.occupancy,
                  currentAcStatus: trip.acStatus,
                  currentIncident: trip.incident,
                ),

                const SizedBox(height: 10),

                Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusPill),
                        onTap: () => ref
                            .read(tripControllerProvider.notifier)
                            .setCrowdsourceEnabled(!trip.crowdsourceEnabled),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 6,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                trip.crowdsourceEnabled
                                    ? Icons.sensors_rounded
                                    : Icons.sensors_off_rounded,
                                size: 17,
                                color: trip.crowdsourceEnabled
                                    ? np.liveGreen
                                    : np.mutedText,
                              ),
                              const SizedBox(width: 6),
                              Expanded(
                                child: Text(
                                  trip.crowdsourceEnabled
                                      ? 'GPS colaborativo anônimo ativo'
                                      : 'Ativar GPS colaborativo anônimo',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 11.5,
                                    color: np.mutedText,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: () =>
                          ref.read(tripControllerProvider.notifier).endTrip(),
                      child: const Text(
                        'Encerrar viagem',
                        style: TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
