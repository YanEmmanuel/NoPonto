import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:noponto/data/models/sync_bundle.dart';

void main() {
  test('pacote embutido de paradas e linhas é válido', () {
    final json = jsonDecode(File('assets/seed/bundle.json').readAsStringSync())
        as Map<String, dynamic>;
    final b = SyncBundle.fromJson(json);
    expect(b.stops.length, greaterThan(1000));
    expect(b.routes.length, greaterThan(50));
  });
}
