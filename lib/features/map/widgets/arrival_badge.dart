import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_theme.dart';
import '../../../core/utils/freshness_helper.dart';
import '../providers/app_providers.dart';

/// Selo visual honesto (anti-fantasma):
/// - GPS ao vivo (`live`): pulso verde + "Atualizado há 6s"
/// - Sinal instável (`delayed`/`stale`): ponto âmbar + "Sem sinal há 3 min"
/// - Tabela teórica (`scheduled`): relógio cinza + "Previsto (tabela)"
/// - Simulação (`simulated`): badge cinza translúcido + "Simulação" (nunca finge ser real)
class ArrivalBadge extends ConsumerStatefulWidget {
  const ArrivalBadge({
    super.key,
    this.etaSeconds,
    this.lastSeenAt,
    this.scheduledTime,
    this.fallbackReturnTime,
    this.fallbackReturnDayLabel,
    this.source = 'official',
    this.compact = false,
  });

  final int? etaSeconds;
  final DateTime? lastSeenAt;
  final DateTime? scheduledTime;
  final String? fallbackReturnTime;
  final String? fallbackReturnDayLabel;
  final String source;
  final bool compact;

  @override
  ConsumerState<ArrivalBadge> createState() => _ArrivalBadgeState();
}

class _ArrivalBadgeState extends ConsumerState<ArrivalBadge>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulseController;

  @override
  void initState() {
    super.initState();
    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulseController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final now = ref.watch(liveClockProvider).valueOrNull ?? DateTime.now();
    final level = FreshnessHelper.resolveLevel(
      widget.lastSeenAt,
      now,
      source: widget.source,
    );
    final freshnessText = FreshnessHelper.formatLabel(
      widget.lastSeenAt,
      now,
      source: widget.source,
    );
    final isDark = Theme.of(context).brightness == Brightness.dark;

    final Color badgeColor;
    switch (level) {
      case SignalFreshnessLevel.live:
        badgeColor = NoPontoColors.accentGreen;
      case SignalFreshnessLevel.delayed:
      case SignalFreshnessLevel.stale:
        badgeColor = NoPontoColors.accentAmber;
      case SignalFreshnessLevel.simulated:
        badgeColor = const Color(0xFF94A3B8);
      case SignalFreshnessLevel.scheduled:
        badgeColor = isDark ? const Color(0xFF9CA3AF) : const Color(0xFF6B7280);
    }

    final bool isScheduled = level == SignalFreshnessLevel.scheduled;
    final bool hasClockTime =
        widget.scheduledTime != null || widget.fallbackReturnTime != null;

    final String primaryEtaText;
    final String secondaryLabel;
    if (isScheduled) {
      if (widget.scheduledTime != null) {
        primaryEtaText =
            DateFormat('HH:mm').format(widget.scheduledTime!.toLocal());
        final diffMin = widget.scheduledTime!.difference(now).inMinutes;
        secondaryLabel = diffMin >= 60
            ? 'Em ${FreshnessHelper.formatDurationMinutes(diffMin)}'
            : 'Previsto (tabela)';
      } else if (widget.fallbackReturnTime != null) {
        primaryEtaText = widget.fallbackReturnTime!;
        secondaryLabel = widget.fallbackReturnDayLabel != null
            ? 'Volta ${widget.fallbackReturnDayLabel}'
            : 'Próxima saída';
      } else {
        primaryEtaText = 'Horários';
        secondaryLabel = 'Toque p/ ver';
      }
    } else {
      primaryEtaText = FreshnessHelper.formatEtaMinutes(widget.etaSeconds);
      secondaryLabel = freshnessText;
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          primaryEtaText,
          style: TextStyle(
            fontSize: widget.compact
                ? 15
                : (isScheduled && !hasClockTime ? 13.5 : 17),
            fontWeight: FontWeight.w700,
            color: level == SignalFreshnessLevel.live
                ? badgeColor
                : Theme.of(context).colorScheme.onSurface,
            fontFeatures: const [FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 2),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (level == SignalFreshnessLevel.live)
              FadeTransition(
                opacity: Tween<double>(begin: 0.35, end: 1.0)
                    .animate(_pulseController),
                child: Container(
                  width: 7,
                  height: 7,
                  decoration: BoxDecoration(
                    color: badgeColor,
                    shape: BoxShape.circle,
                  ),
                ),
              )
            else if (level == SignalFreshnessLevel.scheduled)
              Icon(Icons.schedule_rounded, size: 12, color: badgeColor)
            else if (level == SignalFreshnessLevel.simulated)
              Icon(Icons.science_outlined, size: 12, color: badgeColor)
            else
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: badgeColor,
                  shape: BoxShape.circle,
                ),
              ),
            const SizedBox(width: 4),
            Text(
              secondaryLabel,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: badgeColor,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ],
    );
  }
}
