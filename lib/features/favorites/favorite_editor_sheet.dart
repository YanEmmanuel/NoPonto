import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/theme/app_colors.dart';
import '../../core/theme/app_spacing.dart';
import '../../core/utils/favorite_icon_helper.dart';
import '../../data/models/favorite_item.dart';
import 'favorites_provider.dart';

class FavoriteEditorSheet extends ConsumerStatefulWidget {
  const FavoriteEditorSheet({
    super.key,
    required this.kind,
    required this.refCode,
    required this.defaultLabel,
  });

  final FavoriteKind kind;
  final String refCode;
  final String defaultLabel;

  @override
  ConsumerState<FavoriteEditorSheet> createState() =>
      _FavoriteEditorSheetState();
}

class _FavoriteEditorSheetState extends ConsumerState<FavoriteEditorSheet> {
  late final TextEditingController _labelController;
  String _selectedIconKey = 'home';
  bool _alreadySaved = false;

  @override
  void initState() {
    super.initState();
    final existing = ref.read(favoritesProvider).where(
          (f) => f.kind == widget.kind && f.refCode == widget.refCode,
        );
    if (existing.isNotEmpty) {
      final item = existing.first;
      _labelController = TextEditingController(text: item.label);
      _selectedIconKey = FavoriteIconHelper.normalizeKey(item.emoji);
      _alreadySaved = true;
    } else {
      _labelController = TextEditingController(text: widget.defaultLabel);
      _selectedIconKey = widget.kind == FavoriteKind.route ? 'bus' : 'home';
    }
  }

  @override
  void dispose() {
    _labelController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final np = context.npColors;
    final cs = Theme.of(context).colorScheme;
    final screenWidth = MediaQuery.of(context).size.width;

    return Padding(
      padding: EdgeInsets.only(
        bottom: MediaQuery.of(context).viewInsets.bottom,
      ),
      child: Center(
        heightFactor: 1,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxWidth: screenWidth >= 760 ? 480 : double.infinity,
          ),
          child: Container(
            padding: const EdgeInsets.fromLTRB(22, 14, 22, 26),
            decoration: BoxDecoration(
              color: np.sheetSurface,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(AppSpacing.radiusSheet),
              ),
            ),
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
                const SizedBox(height: 18),
                Text(
                  _alreadySaved
                      ? 'Editar atalho favorito'
                      : 'Salvar atalho de 1 toque',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                      ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Salvo localmente no aparelho, sem precisar de login.',
                  style: TextStyle(
                    fontSize: 12,
                    color: np.mutedText,
                  ),
                ),
                const SizedBox(height: 16),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: FavoriteIconHelper.options.map((opt) {
                    final selected = opt.key == _selectedIconKey;
                    return ChoiceChip(
                      label: Icon(
                        opt.icon,
                        size: 20,
                        color: selected ? np.liveGreen : cs.onSurface,
                      ),
                      selected: selected,
                      showCheckmark: false,
                      selectedColor: np.liveGreenContainer,
                      backgroundColor: np.cardSurface,
                      side: BorderSide.none,
                      shape: RoundedRectangleBorder(
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusChip),
                      ),
                      onSelected: (_) =>
                          setState(() => _selectedIconKey = opt.key),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 16),
                TextField(
                  controller: _labelController,
                  decoration: InputDecoration(
                    labelText:
                        'Nome do atalho (ex: Ponto de Casa, Parada UFPB)',
                    filled: true,
                    fillColor: np.cardSurface,
                    border: OutlineInputBorder(
                      borderRadius:
                          BorderRadius.circular(AppSpacing.radiusButton),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                Row(
                  children: [
                    if (_alreadySaved)
                      TextButton.icon(
                        onPressed: () async {
                          await ref
                              .read(favoritesProvider.notifier)
                              .remove(widget.kind, widget.refCode);
                          if (context.mounted) Navigator.of(context).pop();
                        },
                        icon: const Icon(Icons.delete_outline_rounded),
                        label: const Text('Remover'),
                      ),
                    const Spacer(),
                    FilledButton(
                      onPressed: () async {
                        final label = _labelController.text.trim();
                        if (label.isEmpty) return;
                        await ref.read(favoritesProvider.notifier).save(
                              kind: widget.kind,
                              refCode: widget.refCode,
                              label: label,
                              emoji: _selectedIconKey,
                            );
                        if (context.mounted) Navigator.of(context).pop();
                      },
                      child: const Text('Salvar atalho'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
