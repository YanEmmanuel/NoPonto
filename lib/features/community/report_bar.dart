import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_theme.dart';
import '../map/providers/app_providers.dart';

/// Inteligência Comunitária de 1 Toque (sem formulários e sem login):
/// - Lotação: Vazio / Moderado / Lotado
/// - Conforto: Ar gelando / Sem ar
/// - Ocorrências: Quebrou / Pulou parada
class CommunityReportBar extends ConsumerStatefulWidget {
  const CommunityReportBar({
    super.key,
    required this.routeCode,
    this.vehiclePrefix,
    this.stopCode,
    this.currentOccupancy,
    this.currentAcStatus,
    this.currentIncident,
  });

  final String routeCode;
  final String? vehiclePrefix;
  final String? stopCode;
  final String? currentOccupancy;
  final String? currentAcStatus;
  final String? currentIncident;

  @override
  ConsumerState<CommunityReportBar> createState() => _CommunityReportBarState();
}

class _CommunityReportBarState extends ConsumerState<CommunityReportBar> {
  String? _sendingKey;
  final Set<String> _sentKeys = {};

  Future<void> _send(String category, String value, String label) async {
    final key = '$category:$value';
    if (_sendingKey != null) return;
    setState(() => _sendingKey = key);

    try {
      final repo = ref.read(transitRepositoryProvider);
      final sessionId = ref.read(anonymousSessionIdProvider);
      await repo.submitCommunityReport(
        routeCode: widget.routeCode,
        vehiclePrefix: widget.vehiclePrefix,
        stopCode: widget.stopCode,
        category: category,
        value: value,
        sessionId: sessionId,
      );
      if (!mounted) return;
      setState(() {
        _sentKeys.add(key);
        _sendingKey = null;
      });
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Obrigado! Reporte "$label" enviado à comunidade.'),
          duration: const Duration(seconds: 2),
        ),
      );
    } catch (e) {
      if (!mounted) return;
      setState(() => _sendingKey = null);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Não foi possível enviar agora (ou limite de 10 min atingido).',
          ),
          duration: Duration(seconds: 2),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.npColors;

    Widget chip({
      required String category,
      required String value,
      required String emoji,
      required String label,
      required bool active,
    }) {
      final key = '$category:$value';
      final isHighlighted = active || _sentKeys.contains(key);
      return Padding(
        padding: const EdgeInsets.only(right: 6),
        child: ActionChip(
          visualDensity: VisualDensity.compact,
          backgroundColor: isHighlighted
              ? palette.liveGreenContainer
              : palette.cardSurfaceElevated,
          side: BorderSide.none,
          shape: const StadiumBorder(),
          label: Text(
            '$emoji $label',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: isHighlighted ? palette.liveGreen : null,
            ),
          ),
          onPressed: _sendingKey == null
              ? () => _send(category, value, label)
              : null,
        ),
      );
    }

    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      child: Row(
        children: [
          chip(
            category: 'occupancy',
            value: 'empty',
            emoji: '🟢',
            label: 'Vazio',
            active: widget.currentOccupancy == 'empty',
          ),
          chip(
            category: 'occupancy',
            value: 'moderate',
            emoji: '🟡',
            label: 'Moderado',
            active: widget.currentOccupancy == 'moderate',
          ),
          chip(
            category: 'occupancy',
            value: 'full',
            emoji: '🔴',
            label: 'Lotado',
            active: widget.currentOccupancy == 'full',
          ),
          chip(
            category: 'ac',
            value: 'cold',
            emoji: '❄️',
            label: 'Ar gelando',
            active: widget.currentAcStatus == 'cold',
          ),
          chip(
            category: 'ac',
            value: 'broken',
            emoji: '🔥',
            label: 'Sem ar',
            active: widget.currentAcStatus == 'broken',
          ),
          chip(
            category: 'incident',
            value: 'broken_down',
            emoji: '🔧',
            label: 'Quebrou',
            active: widget.currentIncident == 'broken_down',
          ),
          chip(
            category: 'incident',
            value: 'skipped_stop',
            emoji: '⏩',
            label: 'Pulou parada',
            active: widget.currentIncident == 'skipped_stop',
          ),
        ],
      ),
    );
  }
}
