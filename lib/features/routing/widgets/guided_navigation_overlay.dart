import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../map/providers/app_providers.dart';
import '../../trip/alighting_alarm_service.dart';
import '../routing_provider.dart';

/// Navegação Guiada Passo a Passo (estilo Moovit + Uber):
/// Guia cada etapa: Caminhada até parada -> Embarque -> Contagem de paradas + Alarme -> Caminhada final.
class GuidedNavigationOverlay extends ConsumerWidget {
  const GuidedNavigationOverlay({super.key});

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

    // Quando está na etapa de ônibus, verifica se há carro acompanhado próximo do desembarque
    int? liveStopsRemaining;
    if (leg.isTransit && leg.alightStop != null && mapState.liveVehicles.isNotEmpty) {
      final bus = mapState.liveVehicles.firstWhere(
        (v) =>
            leg.vehiclePrefix != null && v.vehiclePrefix == leg.vehiclePrefix,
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

    if (leg.isWalk) {
      stepIcon = Icons.directions_walk_rounded;
      stepColor = np.transitBlue;
      stepContainer = np.transitBlueContainer;
      title = isLastStep
          ? 'Caminhe até ${leg.toLabel ?? "o destino"}'
          : 'Caminhe até ${leg.toLabel ?? "a parada"}';
      subtitle = leg.instruction ??
          'Ande ${leg.distanceMeters}m (~${leg.durationMinutes} min)';
    } else {
      stepIcon = Icons.directions_bus_rounded;
      stepColor = np.liveGreen;
      stepContainer = np.liveGreenContainer;
      final boardClock = leg.estimatedBoardTime != null
          ? DateFormat('HH:mm').format(leg.estimatedBoardTime!.toLocal())
          : '--:--';
      final alightClock = leg.estimatedAlightTime != null
          ? DateFormat('HH:mm').format(leg.estimatedAlightTime!.toLocal())
          : '--:--';
      title = 'Linha ${leg.shortNumber} · Desça em ${leg.alightStop?.displayLabel ?? "parada"}';
      subtitle = liveStopsRemaining != null
          ? 'Faltam ~$liveStopsRemaining parada(s) · Alarme avisa 2 paradas antes · Previsão de descida $alightClock'
          : 'Embarque ~$boardClock em ${leg.boardStop?.displayLabel} · ${leg.stopsCount} paradas (~${leg.durationMinutes} min) até $alightClock';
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
            // Indicador de progresso das etapas
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: stepContainer,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
                  ),
                  child: Text(
                    'ETAPA $stepNum DE $totalSteps',
                    style: TextStyle(
                      fontSize: 10.5,
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.7,
                      color: stepColor,
                    ),
                  ),
                ),
                const Spacer(),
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
            const SizedBox(height: 12),

            // Barra segmentada de progresso
            Row(
              children: List.generate(totalSteps, (i) {
                final done = i < routing.activeLegIndex;
                final current = i == routing.activeLegIndex;
                return Expanded(
                  child: Container(
                    height: 5,
                    margin: EdgeInsets.only(right: i == totalSteps - 1 ? 0 : 6),
                    decoration: BoxDecoration(
                      color: done
                          ? np.liveGreen
                          : current
                              ? stepColor
                              : np.cardSurfaceElevated,
                      borderRadius:
                          BorderRadius.circular(AppSpacing.radiusPill),
                    ),
                  ),
                );
              }),
            ),

            const SizedBox(height: 14),

            // Instrução da etapa atual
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
                        'Alerta vibratório/sonoro armado 2 paradas antes de ${leg.alightStop?.displayLabel ?? "seu ponto"}.',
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
                          stopsRemaining: liveStopsRemaining ?? 2,
                          remainingMeters: 350,
                        );
                      },
                      child: const Text('Testar'),
                    ),
                  ],
                ),
              ),
            ],

            const SizedBox(height: 14),

            // Ações de navegação passo a passo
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
