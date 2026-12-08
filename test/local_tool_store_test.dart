import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:useful_tools/services/local_tool_store.dart';

void main() {
  late LocalToolStore store;

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    store = const LocalToolStore();
  });

  test('persists favorites and most-recent tools locally', () async {
    await store.setFavorite('compress-image', isFavorite: true);
    await store.recordUse('compress-image');
    await store.recordUse('image-to-pdf');

    final snapshot = await store.load();

    expect(snapshot.favorites, contains('compress-image'));
    expect(snapshot.recentToolIds, ['image-to-pdf', 'compress-image']);
  });

  test('removing a favorite does not remove recent history', () async {
    await store.setFavorite('compress-image', isFavorite: true);
    await store.recordUse('compress-image');

    await store.setFavorite('compress-image', isFavorite: false);
    final snapshot = await store.load();

    expect(snapshot.favorites, isNot(contains('compress-image')));
    expect(snapshot.recentToolIds, ['compress-image']);
  });
}
