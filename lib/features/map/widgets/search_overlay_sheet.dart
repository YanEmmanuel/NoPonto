import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../data/models/favorite_item.dart';
import '../../../data/models/transit_route.dart';
import '../../../data/models/transit_stop.dart';
import '../../favorites/favorite_editor_sheet.dart';
import '../providers/app_providers.dart';

/// Busca direta por número de linha (510, 1500), bairro/terminal (Manaíra, Parque do Sol)
/// ou código de parada (P1582). Segure um item para salvar nos favoritos.
class SearchOverlaySheet extends ConsumerStatefulWidget {
  const SearchOverlaySheet({
    super.key,
    this.initialQuery = '',
    required this.onRouteSelected,
    required this.onStopSelected,
  });

  final String initialQuery;
  final ValueChanged<String> onRouteSelected;
  final ValueChanged<TransitStop> onStopSelected;

  @override
  ConsumerState<SearchOverlaySheet> createState() => _SearchOverlaySheetState();
}

class _SearchOverlaySheetState extends ConsumerState<SearchOverlaySheet> {
  late final TextEditingController _controller;
  Timer? _debounce;
  List<TransitRouteSummary> _routes = const [];
  List<TransitStop> _stops = const [];
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.initialQuery);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _runSearch(widget.initialQuery);
      }
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onQueryChanged(String query) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 250), () {
      _runSearch(query);
    });
  }

  Future<void> _runSearch(String query) async {
    if (!mounted) return;
    setState(() => _loading = true);
    try {
      final repo = ref.read(transitRepositoryProvider);
      final result = await repo.searchAll(query);
      if (!mounted) return;
      setState(() {
        _routes = result.routes;
        _stops = result.stops;
        _loading = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final np = context.npColors;
    final cs = Theme.of(context).colorScheme;
    final screenWidth = MediaQuery.of(context).size.width;

    return Center(
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: screenWidth >= 760 ? 540 : double.infinity,
        ),
        child: Container(
          height: MediaQuery.of(context).size.height * 0.88,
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
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 10),
                child: TextField(
                  controller: _controller,
                  autofocus: true,
                  onChanged: (value) {
                    setState(() {});
                    _onQueryChanged(value);
                  },
                  decoration: InputDecoration(
                    hintText: 'Linha (510, 1500), bairro ou parada (P1582)...',
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      color: np.transitBlue,
                    ),
                    suffixIcon: _controller.text.isNotEmpty
                        ? IconButton(
                            icon: const Icon(Icons.clear_rounded),
                            onPressed: () {
                              _controller.clear();
                              setState(() {});
                              _runSearch('');
                            },
                          )
                        : null,
                    filled: true,
                    fillColor: np.cardSurface,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 14,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(AppSpacing.radiusPill),
                      borderSide: BorderSide.none,
                    ),
                  ),
                ),
              ),
              if (_loading)
                LinearProgressIndicator(
                  minHeight: 2.5,
                  color: np.transitBlue,
                  backgroundColor: np.cardSurface,
                ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                  children: [
                    if (_routes.isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 6, 4, 8),
                        child: Text(
                          'LINHAS (${_routes.length})',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.9,
                            color: np.mutedText,
                          ),
                        ),
                      ),
                      ..._routes.map(
                        (route) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Material(
                            color: np.cardSurface,
                            borderRadius:
                                BorderRadius.circular(AppSpacing.radiusCard),
                            child: InkWell(
                              borderRadius:
                                  BorderRadius.circular(AppSpacing.radiusCard),
                              onTap: () {
                                Navigator.of(context).pop();
                                widget.onRouteSelected(route.code);
                              },
                              onLongPress: () {
                                showModalBottomSheet<void>(
                                  context: context,
                                  isScrollControlled: true,
                                  backgroundColor: Colors.transparent,
                                  builder: (_) => FavoriteEditorSheet(
                                    kind: FavoriteKind.route,
                                    refCode: route.code,
                                    defaultLabel: 'Linha ${route.shortNumber}',
                                  ),
                                );
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 11,
                                        vertical: 7,
                                      ),
                                      decoration: BoxDecoration(
                                        color: np.transitBlueContainer,
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      child: Text(
                                        route.shortNumber,
                                        style: TextStyle(
                                          fontWeight: FontWeight.w800,
                                          fontSize: 13,
                                          color: np.transitBlue,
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
                                            route.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 14,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            route.outboundLabel != null
                                                ? '→ ${route.outboundLabel} · ${route.terminalName}'
                                                : route.terminalName,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: np.mutedText,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Icon(
                                      Icons.chevron_right_rounded,
                                      color: np.mutedText,
                                      size: 20,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                    if (_stops.isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
                        child: Text(
                          'PARADAS (${_stops.length})',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.9,
                            color: np.mutedText,
                          ),
                        ),
                      ),
                      ..._stops.map(
                        (stop) => Padding(
                          padding: const EdgeInsets.only(bottom: 8),
                          child: Material(
                            color: np.cardSurface,
                            borderRadius:
                                BorderRadius.circular(AppSpacing.radiusCard),
                            child: InkWell(
                              borderRadius:
                                  BorderRadius.circular(AppSpacing.radiusCard),
                              onTap: () {
                                Navigator.of(context).pop();
                                widget.onStopSelected(stop);
                              },
                              onLongPress: () {
                                showModalBottomSheet<void>(
                                  context: context,
                                  isScrollControlled: true,
                                  backgroundColor: Colors.transparent,
                                  builder: (_) => FavoriteEditorSheet(
                                    kind: FavoriteKind.stop,
                                    refCode: stop.code,
                                    defaultLabel: stop.displayLabel,
                                  ),
                                );
                              },
                              child: Padding(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 38,
                                      height: 38,
                                      decoration: BoxDecoration(
                                        color: np.liveGreenContainer,
                                        borderRadius: BorderRadius.circular(14),
                                      ),
                                      child: Icon(
                                        Icons.directions_bus_filled_rounded,
                                        size: 20,
                                        color: np.liveGreen,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            '${stop.displayLabel} (${stop.name})',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 14,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            stop.address,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 12,
                                              color: np.mutedText,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    Icon(
                                      Icons.chevron_right_rounded,
                                      color: np.mutedText,
                                      size: 20,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                    if (!_loading && _routes.isEmpty && _stops.isEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 48),
                        child: Column(
                          children: [
                            Container(
                              width: 56,
                              height: 56,
                              decoration: BoxDecoration(
                                color: np.cardSurface,
                                shape: BoxShape.circle,
                              ),
                              child: Icon(
                                Icons.directions_bus_outlined,
                                size: 28,
                                color: np.mutedText,
                              ),
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              'Nenhuma linha ou parada encontrada.',
                              style: TextStyle(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'Segure qualquer item para salvar como atalho de 1 toque.',
                              style: TextStyle(
                                fontSize: 12,
                                color: np.mutedText,
                              ),
                            ),
                          ],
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
  }
}
