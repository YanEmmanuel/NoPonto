import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/theme/app_spacing.dart';
import '../../../core/utils/favorite_icon_helper.dart';
import '../../../data/models/favorite_item.dart';
import '../../../data/models/planned_route.dart';
import '../../favorites/favorites_provider.dart';
import '../../map/providers/app_providers.dart';
import '../routing_provider.dart';

class WhereToSheet extends ConsumerStatefulWidget {
  const WhereToSheet({super.key});

  @override
  ConsumerState<WhereToSheet> createState() => _WhereToSheetState();
}

class _WhereToSheetState extends ConsumerState<WhereToSheet> {
  static const List<PlaceSuggestion> _popularJpaPlaces = [
    PlaceSuggestion(
      id: 'pop:manaira',
      title: 'Manaíra Shopping',
      subtitle: 'Av. Gov. Flávio Ribeiro Coutinho · Manaíra',
      lat: -7.0989,
      lng: -34.8451,
    ),
    PlaceSuggestion(
      id: 'pop:ufpb',
      title: 'UFPB Campus I',
      subtitle: 'Cidade Universitária · Castelo Branco',
      lat: -7.1398,
      lng: -34.8465,
    ),
    PlaceSuggestion(
      id: 'pop:lagoa',
      title: 'Parque da Lagoa (Centro)',
      subtitle: 'Parque Solon de Lucena · Centro',
      lat: -7.1195,
      lng: -34.8819,
    ),
    PlaceSuggestion(
      id: 'pop:tambau',
      title: 'Busto de Tamandaré (Tambaú)',
      subtitle: 'Orla de Tambaú / Cabo Branco',
      lat: -7.1190,
      lng: -34.8240,
    ),
    PlaceSuggestion(
      id: 'pop:mangabeira',
      title: 'Mangabeira Shopping',
      subtitle: 'Av. Hilton Souto Maior · Mangabeira',
      lat: -7.1705,
      lng: -34.8384,
    ),
  ];

  late final TextEditingController _originCtrl;
  late final TextEditingController _destCtrl;
  final FocusNode _originFocus = FocusNode();
  final FocusNode _destFocus = FocusNode();

  bool _editingOrigin = false;
  Timer? _debounce;
  bool _searching = false;
  List<PlaceSuggestion> _suggestions = const [];

  @override
  void initState() {
    super.initState();
    final st = ref.read(routingProvider);
    _originCtrl = TextEditingController(
      text: st.origin?.title ?? 'Minha localização atual',
    );
    _destCtrl = TextEditingController(text: st.destination?.title ?? '');

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      ref.read(routingProvider.notifier).ensureDefaultOrigin();
    });

    _originFocus.addListener(() {
      if (_originFocus.hasFocus) {
        setState(() => _editingOrigin = true);
      }
    });
    _destFocus.addListener(() {
      if (_destFocus.hasFocus) {
        setState(() => _editingOrigin = false);
      }
    });
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _originCtrl.dispose();
    _destCtrl.dispose();
    _originFocus.dispose();
    _destFocus.dispose();
    super.dispose();
  }

  void _onTextChanged(String value) {
    _debounce?.cancel();
    if (value.trim().length < 2) {
      setState(() {
        _suggestions = const [];
        _searching = false;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 280), () async {
      setState(() => _searching = true);
      final mapState = ref.read(mapStateProvider);
      final items = await ref
          .read(transitRepositoryProvider)
          .searchPlaces(value, lat: mapState.userLat, lng: mapState.userLng);
      if (!mounted) return;
      setState(() {
        _suggestions = items;
        _searching = false;
      });
    });
  }

  Future<void> _selectPlace(PlaceSuggestion place) async {
    final notifier = ref.read(routingProvider.notifier);
    if (_editingOrigin) {
      notifier.setOrigin(place);
      _originCtrl.text = place.title;
      setState(() {
        _editingOrigin = false;
        _suggestions = const [];
      });
      if (ref.read(routingProvider).destination == null) {
        _destFocus.requestFocus();
        return;
      }
    } else {
      notifier.setDestination(place);
      _destCtrl.text = place.title;
    }

    final current = ref.read(routingProvider);
    if (current.origin != null && current.destination != null) {
      Navigator.of(context).pop();
      await notifier.calculatePlan();
    }
  }

  Future<void> _selectFavoriteStop(FavoriteItem favorite) async {
    final stop = await ref
        .read(transitRepositoryProvider)
        .getStopDetails(favorite.refCode);
    if (!mounted || stop == null) return;
    await _selectPlace(
      PlaceSuggestion(
        id: 'stop:${stop.code}',
        title: favorite.label,
        subtitle: stop.address,
        lat: stop.lat,
        lng: stop.lng,
        source: 'stop',
      ),
    );
  }

  void _swapLocations() {
    final notifier = ref.read(routingProvider.notifier);
    final current = ref.read(routingProvider);
    if (current.origin == null || current.destination == null) return;
    notifier.swapOriginAndDestination();
    final updated = ref.read(routingProvider);
    _originCtrl.text = updated.origin?.title ?? '';
    _destCtrl.text = updated.destination?.title ?? '';
    setState(() {});
  }

  void _useCurrentLocationForOrigin() {
    final notifier = ref.read(routingProvider.notifier);
    notifier.resetOriginToCurrentLocation();
    _originCtrl.text = 'Minha localização atual';
    setState(() {
      _editingOrigin = false;
      _suggestions = const [];
    });
    if (ref.read(routingProvider).destination == null) {
      _destFocus.requestFocus();
    }
  }

  Future<void> _pickDepartureTime() async {
    final current = ref.read(routingProvider).departureTime;
    final initial = TimeOfDay.fromDateTime(current ?? DateTime.now());
    final picked = await showTimePicker(
      context: context,
      initialTime: initial,
      helpText: 'Horário desejado de saída',
    );
    if (picked == null) return;
    final now = DateTime.now();
    var target = DateTime(
      now.year,
      now.month,
      now.day,
      picked.hour,
      picked.minute,
    );
    if (target.isBefore(now.subtract(const Duration(minutes: 2)))) {
      target = target.add(const Duration(days: 1));
    }
    ref.read(routingProvider.notifier).setDepartureTime(target);
  }

  @override
  Widget build(BuildContext context) {
    final np = context.npColors;
    final cs = Theme.of(context).colorScheme;
    final routing = ref.watch(routingProvider);
    final favoriteStops = ref
        .watch(favoritesProvider)
        .where((f) => f.kind == FavoriteKind.stop)
        .toList();
    final screenWidth = MediaQuery.of(context).size.width;
    final itemsToShow =
        _suggestions.isNotEmpty ? _suggestions : _popularJpaPlaces;
    final canSwap = routing.origin != null && routing.destination != null;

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
                padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Para onde vamos?',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: Theme.of(context).textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w800,
                            ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ActionChip(
                      avatar: Icon(
                        Icons.schedule_rounded,
                        size: 16,
                        color: np.transitBlue,
                      ),
                      label: Text(
                        routing.departureTime == null
                            ? 'Sair agora'
                            : 'Sair ${DateFormat('HH:mm').format(routing.departureTime!)}',
                      ),
                      onPressed: _pickDepartureTime,
                    ),
                    if (routing.departureTime != null) ...[
                      const SizedBox(width: 4),
                      IconButton(
                        tooltip: 'Voltar para Sair agora',
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.close_rounded, size: 18),
                        onPressed: () => ref
                            .read(routingProvider.notifier)
                            .setDepartureTime(null),
                      ),
                    ],
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: np.cardSurface,
                    borderRadius: BorderRadius.circular(AppSpacing.radiusCard),
                  ),
                  child: Row(
                    children: [
                      Column(
                        children: [
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: np.liveGreen,
                              shape: BoxShape.circle,
                            ),
                          ),
                          Container(
                            width: 2,
                            height: 36,
                            margin: const EdgeInsets.symmetric(vertical: 4),
                            color: np.subtleOutline,
                          ),
                          Container(
                            width: 10,
                            height: 10,
                            decoration: BoxDecoration(
                              color: np.transitBlue,
                              borderRadius: BorderRadius.circular(3),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          children: [
                            TextField(
                              controller: _originCtrl,
                              focusNode: _originFocus,
                              onChanged: _onTextChanged,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                              decoration: InputDecoration(
                                isDense: true,
                                hintText: 'Origem (sua localização ou endereço)',
                                filled: true,
                                fillColor: np.sheetSurface,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 11,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(14),
                                  borderSide: BorderSide.none,
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            TextField(
                              controller: _destCtrl,
                              focusNode: _destFocus,
                              autofocus: true,
                              onChanged: _onTextChanged,
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                              ),
                              decoration: InputDecoration(
                                isDense: true,
                                hintText:
                                    'Destino (shopping, bairro, rua, parada)',
                                filled: true,
                                fillColor: np.sheetSurface,
                                contentPadding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 11,
                                ),
                                border: OutlineInputBorder(
                                  borderRadius: BorderRadius.circular(14),
                                  borderSide: BorderSide.none,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      IconButton.filledTonal(
                        tooltip: 'Inverter origem e destino',
                        style: IconButton.styleFrom(
                          backgroundColor: np.sheetSurface,
                        ),
                        icon: Icon(
                          Icons.swap_vert_rounded,
                          size: 20,
                          color: canSwap ? np.transitBlue : np.mutedText,
                        ),
                        onPressed: canSwap ? _swapLocations : null,
                      ),
                    ],
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
                child: Column(
                  children: [
                    if (_editingOrigin)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Material(
                          color: np.liveGreenContainer,
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusButton),
                          child: InkWell(
                            borderRadius:
                                BorderRadius.circular(AppSpacing.radiusButton),
                            onTap: _useCurrentLocationForOrigin,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.my_location_rounded,
                                    size: 19,
                                    color: np.liveGreen,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      'Usar minha localização atual',
                                      style: TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w700,
                                        color: np.liveGreen,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    Material(
                      color: np.transitBlueContainer,
                      borderRadius:
                          BorderRadius.circular(AppSpacing.radiusButton),
                      child: InkWell(
                        borderRadius:
                            BorderRadius.circular(AppSpacing.radiusButton),
                        onTap: () {
                          Navigator.of(context).pop();
                          ref.read(routingProvider.notifier).startMapPicking(
                                _editingOrigin
                                    ? MapPickTarget.origin
                                    : MapPickTarget.destination,
                              );
                        },
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 11,
                          ),
                          child: Row(
                            children: [
                              Icon(
                                Icons.add_location_alt_rounded,
                                size: 20,
                                color: np.transitBlue,
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: Text(
                                  _editingOrigin
                                      ? 'Definir origem diretamente no mapa'
                                      : 'Definir destino diretamente no mapa',
                                  style: TextStyle(
                                    fontSize: 13.5,
                                    fontWeight: FontWeight.w700,
                                    color: np.transitBlue,
                                  ),
                                ),
                              ),
                              Icon(
                                Icons.chevron_right_rounded,
                                color: np.transitBlue,
                                size: 20,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              if (_searching)
                LinearProgressIndicator(
                  minHeight: 2.5,
                  color: np.transitBlue,
                  backgroundColor: np.cardSurface,
                ),
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.fromLTRB(16, 6, 16, 24),
                  children: [
                    if (_suggestions.isEmpty && favoriteStops.isNotEmpty) ...[
                      Padding(
                        padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
                        child: Text(
                          'SEUS FAVORITOS',
                          style: TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            letterSpacing: 0.85,
                            color: np.mutedText,
                          ),
                        ),
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: favoriteStops
                            .map(
                              (fav) => ActionChip(
                                backgroundColor: np.cardSurface,
                                side: BorderSide.none,
                                avatar: Icon(
                                  FavoriteIconHelper.resolveIcon(fav.emoji),
                                  size: 16,
                                  color: np.transitBlue,
                                ),
                                label: Text(fav.label),
                                onPressed: () => _selectFavoriteStop(fav),
                              ),
                            )
                            .toList(),
                      ),
                      const SizedBox(height: 14),
                    ],
                    Padding(
                      padding: const EdgeInsets.fromLTRB(4, 4, 4, 8),
                      child: Text(
                        _suggestions.isNotEmpty
                            ? 'RESULTADOS EM JOÃO PESSOA (${_suggestions.length})'
                            : 'DESTINOS POPULARES EM JOÃO PESSOA',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.85,
                          color: np.mutedText,
                        ),
                      ),
                    ),
                    ...itemsToShow.map(
                      (place) => Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: Material(
                          color: np.cardSurface,
                          borderRadius:
                              BorderRadius.circular(AppSpacing.radiusCard),
                          child: InkWell(
                            borderRadius:
                                BorderRadius.circular(AppSpacing.radiusCard),
                            onTap: () => _selectPlace(place),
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
                                      color: place.source == 'stop'
                                          ? np.liveGreenContainer
                                          : np.cardSurfaceElevated,
                                      borderRadius: BorderRadius.circular(13),
                                    ),
                                    child: Icon(
                                      place.source == 'stop'
                                          ? Icons.directions_bus_filled_rounded
                                          : Icons.location_on_rounded,
                                      size: 20,
                                      color: place.source == 'stop'
                                          ? np.liveGreen
                                          : np.transitBlue,
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          place.title,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                            fontSize: 14,
                                          ),
                                        ),
                                        const SizedBox(height: 2),
                                        Text(
                                          place.subtitle,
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
                                ],
                              ),
                            ),
                          ),
                        ),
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
