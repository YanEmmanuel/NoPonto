enum SignalFreshnessLevel {
  live,
  delayed,
  stale,
  scheduled,
  simulated,
}

class FreshnessHelper {
  const FreshnessHelper._();

  static SignalFreshnessLevel resolveLevel(
    DateTime? lastSeenAt,
    DateTime now, {
    String source = 'official',
  }) {
    if (source == 'simulated') return SignalFreshnessLevel.simulated;
    if (lastSeenAt == null) return SignalFreshnessLevel.scheduled;
    final ageSec = now.difference(lastSeenAt).inSeconds;
    if (ageSec <= 45) return SignalFreshnessLevel.live;
    if (ageSec <= 180) return SignalFreshnessLevel.delayed;
    if (ageSec <= 300) return SignalFreshnessLevel.stale;
    return SignalFreshnessLevel.scheduled;
  }

  /// Texto transparente anti-fantasma:
  /// - live: "Atualizado há 6s" (ou "Comunitário · há 6s")
  /// - delayed/stale: "Sem sinal há 3 min"
  /// - scheduled: "Previsto (tabela)"
  /// - simulated: "Simulação"
  static String formatLabel(
    DateTime? lastSeenAt,
    DateTime now, {
    String source = 'official',
  }) {
    if (source == 'simulated') return 'Simulação';
    if (lastSeenAt == null) return 'Previsto (tabela)';

    final ageSec = now.difference(lastSeenAt).inSeconds.clamp(0, 86400);
    if (ageSec <= 45) {
      return source == 'crowd'
          ? 'Comunitário · há ${ageSec}s'
          : 'Atualizado há ${ageSec}s';
    }
    final mins = (ageSec / 60).ceil().clamp(1, 99);
    if (ageSec <= 300) {
      return 'Sem sinal há $mins min';
    }
    return 'Previsto (tabela)';
  }

  /// Formata minutos totais de forma humana e fácil de ler (ex: "42 min", "1h 15min", "5h").
  static String formatDurationMinutes(int totalMinutes) {
    if (totalMinutes <= 0) return 'Agora';
    if (totalMinutes < 60) return '$totalMinutes min';
    final hours = totalMinutes ~/ 60;
    final mins = totalMinutes % 60;
    if (mins == 0) return '${hours}h';
    return '${hours}h ${mins}min';
  }

  /// Versão compacta para pílulas e chips (ex: "3m", "1h 20m", "2h").
  static String formatDurationCompact(int totalMinutes) {
    if (totalMinutes <= 0) return 'Agora';
    if (totalMinutes < 60) return '${totalMinutes}m';
    final hours = totalMinutes ~/ 60;
    final mins = totalMinutes % 60;
    if (mins == 0) return '${hours}h';
    return '${hours}h ${mins}m';
  }

  static String formatEtaMinutes(int? etaSeconds) {
    if (etaSeconds == null) return 'Ver grade';
    if (etaSeconds <= 60) return 'Chegando';
    final mins = (etaSeconds / 60).round();
    return formatDurationMinutes(mins);
  }
}
