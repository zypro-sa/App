import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'engine/rules.dart';

SupabaseClient get _db => Supabase.instance.client;

/// دراسة محفوظة.
class CalcStudy {
  const CalcStudy({
    required this.id,
    required this.kind,
    required this.title,
    required this.inputs,
    required this.results,
    required this.estimated,
    required this.createdAt,
  });
  final String id;
  final String kind; // units | collective
  final String title;
  final Map<String, dynamic> inputs;
  final Map<String, dynamic> results;
  final bool estimated;
  final DateTime createdAt;

  factory CalcStudy.fromMap(Map<String, dynamic> m) => CalcStudy(
        id: m['id'] as String,
        kind: m['kind'] as String,
        title: (m['title'] ?? '') as String,
        inputs: Map<String, dynamic>.from(m['inputs'] as Map),
        results: Map<String, dynamic>.from(m['results'] as Map),
        estimated: m['estimated'] == true,
        createdAt: DateTime.parse(m['created_at'] as String).toLocal(),
      );
}

/// القواعد المحمّلة ومصدرها.
class LoadedRules {
  const LoadedRules(this.rules, {this.fromServer = true});
  final RuleSet rules;
  final bool fromServer;
}

class CalculatorRepository {
  /// يحمّل القواعد من الخادم ويكمّل الناقص من القواعد المضمّنة.
  Future<LoadedRules> rules() async {
    try {
      final rows = await _db.from('calc_rules').select('code, value, status, pages');
      final byCode = {for (final r in defaultRules) r.code: r};
      String version = '';
      for (final row in rows) {
        final code = row['code'] as String;
        final base = byCode[code];
        if (base == null) continue; // قاعدة لا يعرفها هذا الإصدار من التطبيق
        byCode[code] = base.copyWith(
          value: (row['value'] as num).toDouble(),
          status: RuleStatus.from(row['status'] as String?),
          pages: (row['pages'] ?? base.pages) as String,
        );
      }
      final upd = await _db.from('calc_rules').select('updated_at').order('updated_at', ascending: false).limit(1);
      if (upd.isNotEmpty) version = upd.first['updated_at'] as String;
      return LoadedRules(RuleSet(byCode.values, version: version.isEmpty ? 'server' : version));
    } catch (_) {
      return LoadedRules(RuleSet.defaults(), fromServer: false);
    }
  }

  Future<List<CalcStudy>> studies() async {
    final rows = await _db
        .from('calc_studies')
        .select('id, kind, title, inputs, results, estimated, created_at')
        .isFilter('deleted_at', null)
        .order('created_at', ascending: false)
        .limit(100);
    return [for (final r in rows) CalcStudy.fromMap(r)];
  }

  Future<void> saveStudy({
    required String kind,
    required String title,
    required Map<String, dynamic> inputs,
    required Map<String, dynamic> results,
    required bool estimated,
    required RuleSet rules,
    required Iterable<String> ruleCodes,
  }) async {
    final versions = {
      for (final c in ruleCodes) c: {'value': rules.v(c), 'status': rules.rule(c).status.db},
    };
    await _db.from('calc_studies').insert({
      'kind': kind,
      'title': title,
      'inputs': inputs,
      'results': results,
      'estimated': estimated,
      'rule_versions': {'set': rules.version, 'rules': versions},
      'created_by': _db.auth.currentUser!.id,
    });
  }

  Future<void> deleteStudy(String id) => _db
      .from('calc_studies')
      .update({'deleted_at': DateTime.now().toUtc().toIso8601String()}).eq('id', id);
}

final calculatorRepoProvider = Provider((_) => CalculatorRepository());
final calcRulesProvider = FutureProvider<LoadedRules>((ref) => ref.watch(calculatorRepoProvider).rules());
final calcStudiesProvider = FutureProvider<List<CalcStudy>>((ref) => ref.watch(calculatorRepoProvider).studies());
