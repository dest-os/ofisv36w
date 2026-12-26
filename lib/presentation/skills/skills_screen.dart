import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import '../../application/office/approval_store.dart';
import '../../application/office/office_hub.dart';
import '../../application/office/provider_store.dart';
import '../../application/skills/skill_store.dart';
import '../../core/result/ares_result.dart';
import '../../core/security/cost_policy.dart';
import '../../domain/ai/ai_request.dart';
import '../../domain/ai/ai_response.dart';
import '../../infrastructure/codegen/provider_router_gateway.dart';
import '../../infrastructure/storage/json_file_store.dart';

/// Skill ekranı. Kaynak yalnızca Anthropic'in resmî GitHub deposudur.
class SkillsScreen extends StatefulWidget {
  const SkillsScreen({super.key});

  @override
  State<SkillsScreen> createState() => _SkillsScreenState();
}

class _SkillsScreenState extends State<SkillsScreen> {
  List<Map<String, String>> _skills = [];
  List<String> _remote = [];
  String _status = '';
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    SkillStore.all().then((s) {
      if (mounted) setState(() => _skills = s);
    });
  }

  Future<String> _get(String url) async {
    final client = HttpClient()..connectionTimeout = const Duration(seconds: 20);
    try {
      final request = await client.getUrl(Uri.parse(url));
      request.headers.set('User-Agent', 'ares-ofis');
      final response = await request.close().timeout(const Duration(seconds: 30));
      if (response.statusCode != 200) throw HttpException('GitHub ${response.statusCode}');
      return await response.transform(utf8.decoder).join().timeout(const Duration(seconds: 30));
    } finally {
      client.close(force: true);
    }
  }

  Future<void> _run(String status, Future<void> Function() job) async {
    setState(() {
      _busy = true;
      _status = status;
    });
    var result = 'Tamamlandı.';
    try {
      await job();
    } catch (e) {
      result = 'Olmadı: $e';
    }
    if (mounted) {
      setState(() {
        _busy = false;
        _status = result;
      });
    }
  }

  Future<void> _list() => _run('Liste alınıyor…', () async {
        final data = jsonDecode(await _get('https://api.github.com/repos/anthropics/skills/contents/skills')) as List;
        _remote = [for (final e in data) '${(e as Map)['name']}'];
      });

  Future<void> _install(String name) => _run('$name Türkçeleştiriliyor…', () async {
        var source = await _get('https://raw.githubusercontent.com/anthropics/skills/main/skills/$name/SKILL.md');
        if (source.length > 3500) source = source.substring(0, 3500);
        final store = JsonFileStore();
        final providers = ProviderStore(store: store);
        final approvals = ApprovalStore(store: store);
        await providers.load();
        await approvals.load();
        SkillStore.request = '';
        final router = ProviderRouterGateway(providers: providers, approvals: approvals, hub: OfficeHub());
        final result = await router.generateFor(
          AiRequest(
            instruction: 'Aşağıdaki skill dosyasını sade Türkçeye çevirip kısalt. Biçim: ilk satır "AD: kısa Türkçe ad", '
                'ikinci satır "ANAHTAR: kullanıcının yazabileceği 6 Türkçe kelime, virgülle", sonra talimat.\n\n$source',
            costClass: AiCostClass.free,
          ),
          excludeEmbedded: true,
        );
        if (result is! AresSuccess<AiResponse>) throw Exception('Çeviri yapılamadı');
        final lines = result.value.text.trim().split('\n');
        String field(String tag, String fallback) {
          for (final line in lines) {
            final clean = line.replaceAll('*', '').trim();
            if (clean.startsWith(tag)) return clean.substring(tag.length).trim();
          }
          return fallback;
        }

        await _add({
          'name': field('AD:', name),
          'keys': field('ANAHTAR:', name),
          'body': lines.where((l) => !l.contains('AD:') && !l.contains('ANAHTAR:')).join('\n').trim(),
          'source': name,
        });
      });

  Future<void> _add(Map<String, String> skill) async {
    _skills = [..._skills.where((s) => s['source'] != skill['source']), skill];
    await SkillStore.save(_skills);
  }

  void _open(Map<String, String> skill) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(skill['name'] ?? ''),
        content: SingleChildScrollView(
          child: SelectableText('Anahtar kelimeler: ${skill['keys']}\n\n${skill['body']}'),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              Navigator.pop(ctx);
              _skills = _skills.where((s) => s != skill).toList();
              await SkillStore.save(_skills);
              if (mounted) setState(() {});
            },
            child: const Text('Sil'),
          ),
          FilledButton(onPressed: () => Navigator.pop(ctx), child: const Text('Kapat')),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('SKILL\'LER')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          if (_busy) const LinearProgressIndicator(),
          if (_status.isNotEmpty) Text(_status),
          const Text('Yüklü skill\'ler (dokunun: oku veya sil)'),
          for (final s in _skills)
            ListTile(title: Text(s['name'] ?? ''), subtitle: Text(s['keys'] ?? ''), onTap: () => _open(s)),
          FilledButton(onPressed: _busy ? null : _list, child: const Text('GitHub\'dan skill listesini getir')),
          for (final name in _remote)
            ListTile(
              title: Text(name),
              trailing: TextButton(onPressed: _busy ? null : () => _install(name), child: const Text('Yükle')),
            ),
        ],
      ),
    );
  }
}
