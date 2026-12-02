enum FavoriteKind { stop, route }

class FavoriteItem {
  const FavoriteItem({
    this.id,
    required this.kind,
    required this.refCode,
    required this.label,
    required this.emoji,
    this.sortOrder = 0,
  });

  final int? id;
  final FavoriteKind kind;
  final String refCode;
  final String label;
  final String emoji;
  final int sortOrder;

  Map<String, Object?> toSqliteRow() => {
        if (id != null) 'id': id,
        'kind': kind == FavoriteKind.stop ? 'stop' : 'route',
        'ref_code': refCode,
        'label': label,
        'emoji': emoji,
        'sort_order': sortOrder,
      };

  factory FavoriteItem.fromSqliteRow(Map<String, Object?> row) {
    return FavoriteItem(
      id: (row['id'] as num?)?.toInt(),
      kind: row['kind'] == 'route' ? FavoriteKind.route : FavoriteKind.stop,
      refCode: row['ref_code'] as String,
      label: row['label'] as String,
      emoji: row['emoji'] as String,
      sortOrder: (row['sort_order'] as num?)?.toInt() ?? 0,
    );
  }
}
