import '../../infrastructure/storage/json_file_store.dart';

/// Skill'ler yalnızca yazılı talimattır; hiçbir kod çalıştırılmaz.
class SkillStore {
  /// Kullanıcının o anki isteği; uygun skill buna göre seçilir.
  static String request = '';

  static final JsonFileStore _store = JsonFileStore();

  static Future<List<Map<String, String>>> all() async {
    final raw = await _store.read('skills.json');
    if (raw is! List) return [];
    return raw.whereType<Map>().map((m) => m.map((k, v) => MapEntry('$k', '$v'))).toList();
  }

  static Future<void> save(List<Map<String, String>> skills) => _store.write('skills.json', skills);

  static Future<String> guidance() async {
    final text = request.toLowerCase();
    if (text.isEmpty) return '';
    Map<String, String>? best;
    var score = 0;
    for (final skill in await all()) {
      final hits = (skill['keys'] ?? '')
          .split(',')
          .map((k) => k.trim().toLowerCase())
          .where((k) => k.length > 2 && text.contains(k))
          .length;
      if (hits > score) {
        score = hits;
        best = skill;
      }
    }
    if (best == null) return '';
    return 'Şu skill talimatına uy (${best['name']}):\n${best['body']}\n\n';
  }
}
