import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../data/models/favorite_item.dart';
import '../../data/repositories/transit_repository.dart';
import '../map/providers/app_providers.dart';

class FavoritesNotifier extends StateNotifier<List<FavoriteItem>> {
  FavoritesNotifier(this._repo) : super(const []) {
    load();
  }

  final TransitRepository _repo;

  Future<void> load() async {
    try {
      state = await _repo.getFavorites();
    } catch (_) {
      // Banco ainda inicializando ou indisponível: mantém lista segura vazia
    }
  }

  bool isFavorite(FavoriteKind kind, String refCode) {
    return state.any((f) => f.kind == kind && f.refCode == refCode);
  }

  Future<void> save({
    required FavoriteKind kind,
    required String refCode,
    required String label,
    required String emoji,
  }) async {
    await _repo.upsertFavorite(
      FavoriteItem(
        kind: kind,
        refCode: refCode,
        label: label.trim(),
        emoji: emoji,
        sortOrder: state.length,
      ),
    );
    await load();
  }

  Future<void> remove(FavoriteKind kind, String refCode) async {
    await _repo.deleteFavorite(kind, refCode);
    await load();
  }
}

final favoritesProvider =
    StateNotifierProvider<FavoritesNotifier, List<FavoriteItem>>((ref) {
  return FavoritesNotifier(ref.watch(transitRepositoryProvider));
});
