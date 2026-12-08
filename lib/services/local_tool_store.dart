import 'package:shared_preferences/shared_preferences.dart';

class ToolStoreSnapshot {
  const ToolStoreSnapshot({
    required this.favorites,
    required this.recentToolIds,
  });

  final Set<String> favorites;
  final List<String> recentToolIds;
}

class LocalToolStore {
  const LocalToolStore();

  static const _favoritesKey = 'favorite_tool_ids';
  static const _recentToolsKey = 'recent_tool_ids';
  static const _maxRecentTools = 8;

  Future<ToolStoreSnapshot> load() async {
    final preferences = await SharedPreferences.getInstance();
    return ToolStoreSnapshot(
      favorites: preferences.getStringList(_favoritesKey)?.toSet() ?? {},
      recentToolIds: preferences.getStringList(_recentToolsKey) ?? [],
    );
  }

  Future<void> setFavorite(String toolId, {required bool isFavorite}) async {
    final preferences = await SharedPreferences.getInstance();
    final favorites = preferences.getStringList(_favoritesKey)?.toSet() ?? {};
    if (isFavorite) {
      favorites.add(toolId);
    } else {
      favorites.remove(toolId);
    }

    final saved = await preferences.setStringList(
      _favoritesKey,
      favorites.toList()..sort(),
    );
    if (!saved) {
      throw StateError('Could not save your favorite tools on this device.');
    }
  }

  Future<List<String>> recordUse(String toolId) async {
    final preferences = await SharedPreferences.getInstance();
    final recent = preferences.getStringList(_recentToolsKey) ?? [];
    final updated = [
      toolId,
      ...recent.where((id) => id != toolId),
    ].take(_maxRecentTools).toList();
    final saved = await preferences.setStringList(_recentToolsKey, updated);
    if (!saved) {
      throw StateError('Could not save your recent tools on this device.');
    }
    return updated;
  }
}
