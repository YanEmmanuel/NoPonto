import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/freshness_helper.dart';
import '../../../data/models/planned_route.dart';
import '../routing_provider.dart';

class RouteOptionsSheet extends ConsumerWidget {
  const RouteOptionsSheet({
    super.key,
    this.isDesktopRail = false,
    required this.onEditOriginDestination,
  });

  final bool isDesktopRail;
  final VoidCallback onEditOriginDestination;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final routing = ref.watch(routingProvider);
    final np = context.npColors;
    final plan = routing.plan;

    Widget buildContent(ScrollController? controller) {
      return Container(
        decoration: BoxDecoration(
          color: np.sheetSurface,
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
          child: Column(
            children: [
              if (!isDesktopRail)
                Center(
                  child: Container(
                    margin: const EdgeInsets.only(top: 10, bottom: 8),
                    width: 38,
                    height: 4,
                    decoration: BoxDecoration(
                      color: np.mutedText.withValues(alpha: 0.35),
                      borderRadius:
                          BorderRadius.circular(AppSpacing.radiusPill),
                    ),
                  ),
                ),

              Padding(
                padding: EdgeInsets.fromLTRB(16, isDesktopRail ? 16 : 6, 12, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: onEditOriginDestination,
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 4,
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${routing.origin?.title ?? "Origem"} → ${routing.destination?.title ?? "Destino"}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context)
                                    .textTheme
                                    .titleMedium
                                    ?.copyWith(fontWeight: FontWeight.w800),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                routing.departureTime == null
                                    ? 'Sair agora · Toque para alterar'
                                    : 'Saída às ${DateFormat('HH:mm').format(routing.departureTime!)} · Toque para alterar',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: np.mutedText,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    IconButton.filledTonal(
                      style: IconButton.styleFrom(
                        backgroundColor: np.cardSurface,
                      ),
                      icon: const Icon(Icons.close_rounded, size: 20),
                      onPressed: () =>
                          ref.read(routingProvider.notifier).clearRouting(),
                    ),
                  ],
                ),
              ),

              if (routing.isLoading)
                Expanded(
                  child: Center(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        CircularProgressIndicator(color: np.transitBlue),
                        const SizedBox(height: 14),
                        const Text(
                          'Calculando melhores rotas e cruzando GPS ao vivo...',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  ),
                )
              else if (routing.errorMessage != null)
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text(routing.errorMessage!),
                )
              else if (plan == null || plan.itineraries.isEmpty)
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: np.amberContainer,
                      borderRadius:
                          BorderRadius.circular(AppSpacing.radiusCard),
                    ),
                    child: Text(
                      plan?.notice ??
                          'Nenhuma rota de ônibus encontrada entre esses pontos.',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                )
              else
                Expanded(
                  child: ListView(
                    controller: controller,
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
                    children: [
                      if (plan.notice != null) ...[
                        Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(12),
                          decoration: BoxDecoration(
                            color: np.amberContainer,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Text(
                            plan.notice!,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: np.amber,
                            ),
                          ),
                        ),
                      ],
                      ...plan.itineraries.asMap().entries.map((entry) {
                        final idx = entry.key;
                        final it = entry.value;
                        final selected = idx == routing.selectedItineraryIndex;
                        return _ItineraryCard(
                          itinerary: it,
                          selected: selected,
                          onTap: () => ref
                              .read(routingProvider.notifier)
                              .selectItinerary(idx),
                        )
                            .animate(delay: (idx * 45).ms)
                            .fadeIn(duration: 220.ms)
                            .slideY(begin: 0.05, end: 0);
                      }),
                    ],
                  ),
                ),

              if (routing.selectedItinerary != null)
                Container(
                  padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
                  decoration: BoxDecoration(
                    color: np.sheetSurface,
                    border: Border(top: BorderSide(color: np.subtleOutline)),
                  ),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                        backgroundColor: NoPontoColors.accentGreen,
                        foregroundColor: const Color(0xFF051B10),
                        padding: const EdgeInsets.symmetric(vertical: 15),
                      ),
                      icon: const Icon(Icons.navigation_rounded, size: 20),
                      label: Text(
                        routing.selectedItinerary!.transitLegs.isEmpty
                            ? 'Iniciar caminhada · Chegada às ${DateFormat('HH:mm').format(routing.selectedItinerary!.estimatedArrivalTime.toLocal())}'
                            : 'Iniciar Viagem · Chegada às ${DateFormat('HH:mm').format(routing.selectedItinerary!.estimatedArrivalTime.toLocal())}',
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                      onPressed: () => ref
                          .read(routingProvider.notifier)
                          .startGuidedNavigation(),
                    ),
                  ),
                ),
            ],
          ),
        ),
      );
    }

    if (isDesktopRail) {
      return buildContent(null);
    }

    return DraggableScrollableSheet(
      initialChildSize: 0.48,
      minChildSize: 0.28,
      maxChildSize: 0.88,
      snap: true,
      snapSizes: const [0.28, 0.48, 0.88],
      builder: (_, scrollController) => buildContent(scrollController),
    );
  }
}

class _ItineraryCard extends StatelessWidget {
  const _ItineraryCard({
    required this.itinerary,
    required this.selected,
    required this.onTap,
  });

  final PlannedItinerary itinerary;
  final bool selected;
  final VoidCallback onTap;

  (IconData, String) _categoryInfo(String cat) {
    switch (cat) {
      case 'FASTEST':
        return (Icons.bolt_rounded, 'Mais Rápido');
      case 'LEAST_WALKING':
        return (Icons.directions_walk_rounded, 'Menos Caminhada');
      case 'MOST_RELIABLE':
        return (Icons.sensors_rounded, 'Mais Confiável');
      default:
        return (Icons.route_rounded, cat);
    }
  }

  @override
  Widget build(BuildContext context) {
    final np = context.npColors;
    final arrivalStr =
        DateFormat('HH:mm').format(itinerary.estimatedArrivalTime.toLocal());

    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 180),
        margin: const EdgeInsets.only(bottom: 12),
        padding: const EdgeInsets.all(15),
        decoration: BoxDecoration(
          color: selected ? np.cardSurfaceElevated : np.cardSurface,
          borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
          border: Border.all(
            color: selected ? np.transitBlue : Colors.transparent,
            width: 2,
          ),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      ...itinerary.categories.map((cat) {
                        final (iconData, labelText) = _categoryInfo(cat);
                        final fgColor = cat == 'FASTEST'
                            ? np.transitBlue
                            : cat == 'MOST_RELIABLE'
                                ? np.liveGreen
                                : np.amber;
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 9,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: cat == 'FASTEST'
                                ? np.transitBlueContainer
                                : cat == 'MOST_RELIABLE'
                                    ? np.liveGreenContainer
                                    : np.amberContainer,
                            borderRadius:
                                BorderRadius.circular(AppSpacing.radiusPill),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(iconData, size: 12.5, color: fgColor),
                              const SizedBox(width: 4),
                              Text(
                                labelText,
                                style: TextStyle(
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w800,
                                  color: fgColor,
                                ),
                              ),
                            ],
                          ),
                        );
                      }),
                      if (itinerary.isLiveGps)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: np.liveGreenContainer,
                            borderRadius:
                                BorderRadius.circular(AppSpacing.radiusPill),
                          ),
                          child: Text(
                            '● GPS Ativo',
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w800,
                              color: np.liveGreen,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      FreshnessHelper.formatDurationMinutes(
                        itinerary.totalDurationMinutes,
                      ),
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w800,
                            fontFeatures: const [FontFeature.tabularFigures()],
                          ),
                    ),
                    Text(
                      'Chega $arrivalStr',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: np.liveGreen,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ],
                ),
              ],
            ),

            const SizedBox(height: 11),

            Wrap(
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 5,
              runSpacing: 6,
              children: [
                for (var i = 0; i < itinerary.legs.length; i++) ...[
                  if (i > 0)
                    Icon(
                      Icons.arrow_forward_ios_rounded,
                      size: 11,
                      color: np.mutedText,
                    ),
                  _LegChip(leg: itinerary.legs[i]),
                ],
              ],
            ),

            const SizedBox(height: 10),

            Row(
              children: [
                Icon(Icons.directions_run_rounded,
                    size: 15, color: np.transitBlue),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    itinerary.leaveHomeInstruction,
                    style: TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: Theme.of(context).colorScheme.onSurface,
                    ),
                  ),
                ),
              ],
            ),

            const SizedBox(height: 6),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.directions_walk_rounded,
                      size: 13.5,
                      color: np.mutedText,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      '${itinerary.walkingMeters}m a pé',
                      style: TextStyle(fontSize: 11.5, color: np.mutedText),
                    ),
                  ],
                ),
                if (itinerary.transitLegs.isEmpty)
                  Text(
                    '· Trajeto a pé (sem tarifa)',
                    style: TextStyle(fontSize: 11.5, color: np.liveGreen),
                  )
                else if (itinerary.hasFreeIntegration)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: np.liveGreenContainer,
                      borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.confirmation_number_rounded,
                          size: 12,
                          color: np.liveGreen,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          'Integração Gratuita · ${itinerary.integrationCardName}',
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w800,
                            color: np.liveGreen,
                          ),
                        ),
                      ],
                    ),
                  )
                else if (itinerary.totalFareType == 'SINGLE')
                  Text(
                    '· Tarifa única',
                    style: TextStyle(fontSize: 11.5, color: np.mutedText),
                  )
                else
                  Text(
                    '· 2 tarifas',
                    style: TextStyle(fontSize: 11.5, color: np.amber),
                  ),
              ],
            ),

            if (selected) ...[
              const SizedBox(height: 12),
              Divider(height: 1, color: np.subtleOutline),
              const SizedBox(height: 10),
              ...itinerary.legs.map((leg) {
                if (leg.isWalk) {
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 7),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Icon(
                          Icons.directions_walk_rounded,
                          size: 16,
                          color: np.mutedText,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            leg.instruction ??
                                'Ande ${leg.distanceMeters}m (${leg.durationMinutes} min)',
                            style: TextStyle(
                              fontSize: 12,
                              color: np.mutedText,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                }

                final boardClock = leg.estimatedBoardTime != null
                    ? DateFormat('HH:mm')
                        .format(leg.estimatedBoardTime!.toLocal())
                    : '--:--';
                final alightClock = leg.estimatedAlightTime != null
                    ? DateFormat('HH:mm')
                        .format(leg.estimatedAlightTime!.toLocal())
                    : '--:--';

                return Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.directions_bus_rounded,
                        size: 16,
                        color: np.transitBlue,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Linha ${leg.shortNumber} · ${leg.routeName ?? ''}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Text(
                              'Embarque $boardClock (${leg.boardStop?.displayLabel}) → Desça $alightClock (${leg.alightStop?.displayLabel}) · ${leg.stopsCount} paradas',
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
                );
              }),
            ],
          ],
        ),
      ),
    );
  }
}

class _LegChip extends StatelessWidget {
  const _LegChip({required this.leg});

  final RouteLeg leg;

  @override
  Widget build(BuildContext context) {
    final np = context.npColors;
    if (leg.isWalk) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: np.sheetSurface,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(
              Icons.directions_walk_rounded,
              size: 13,
              color: np.mutedText,
            ),
            const SizedBox(width: 3),
            Text(
              FreshnessHelper.formatDurationCompact(leg.durationMinutes),
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: np.mutedText,
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: np.transitBlue,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(
            Icons.directions_bus_rounded,
            size: 13,
            color: Colors.white,
          ),
          const SizedBox(width: 4),
          Text(
            leg.shortNumber ?? '',
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w800,
              color: Colors.white,
              fontFeatures: [FontFeature.tabularFigures()],
            ),
          ),
        ],
      ),
    );
  }
}
