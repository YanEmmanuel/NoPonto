import 'package:flutter/material.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';

/// Radar da Parada: só exibe quando há 2 ou mais usuários aguardando,
/// protegendo a privacidade de quem está sozinho no ponto.
class StopPresenceBadge extends StatelessWidget {
  const StopPresenceBadge({super.key, required this.waitingCount});

  final int waitingCount;

  @override
  Widget build(BuildContext context) {
    if (waitingCount < 2) return const SizedBox.shrink();

    final np = context.npColors;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(
        color: np.transitBlueContainer,
        borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            Icons.groups_rounded,
            size: 14,
            color: np.transitBlue,
          ),
          const SizedBox(width: 5),
          Text(
            '$waitingCount aguardando aqui',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: np.transitBlue,
            ),
          ),
        ],
      ),
    );
  }
}
