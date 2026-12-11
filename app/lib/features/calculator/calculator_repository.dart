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
    this.clientId,
    this.clientName,
    this.createdBy,
    this.ruleSet = '',
    this.serialYear,
    this.serialNo,
    this.revision = 0,
  });
  final String id;
  final String kind; // units | collective
  final String title;
  final Map<String, dynamic> inputs;
  final Map<String, dynamic> results;
  final bool estimated;
  final DateTime createdAt;
  final String? clientId;
  final String? clientName;
  final String? createdBy;
  final String ruleSet;
  final int? serialYear;
  final int? serialNo;
  final int revision; // 0 = الأصل، 1+ = نسخة محدثة

  /// رقم الدراسة: RC-2026-0001، والنسخة المحدثة RC-2026-0001-R1.
  String get number {
    if (serialNo == null || serialYear == null) return id.replaceAll('-', '').substring(0, 8).toUpperCase();
    final base = 'RC-$serialYear-${serialNo.toString().padLeft(4, '0')}';
    return revision > 0 ? '$base-R$revision' : base;
  }

  factory CalcStudy.fromMap(Map<String, dynamic> m) => CalcStudy(
        id: m['id'] as String,
        kind: m['kind'] as String,
        title: (m['title'] ?? '') as String,
        inputs: Map<String, dynamic>.from(m['inputs'] as Map),
        results: Map<String, dynamic>.from(m['results'] as Map),
        estimated: m['estimated'] == true,
        createdAt: DateTime.parse(m['created_at'] as String).toLocal(),
        clientId: m['client_id'] as String?,
        clientName: (m['client'] as Map?)?['name'] as String?,
        createdBy: (m['author'] as Map?)?['name'] as String?,
        ruleSet: ((m['rule_versions'] as Map?)?['set'] ?? '') as String,
        serialYear: (m['serial_year'] as num?)?.toInt(),
        serialNo: (m['serial_no'] as num?)?.toInt(),
        revision: (m['revision'] as num?)?.toInt() ?? 0,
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
        .select('id, kind, title, inputs, results, estimated, created_at, client_id, rule_versions, serial_year, serial_no, revision, '
            'client:clients(name), author:profiles!calc_studies_created_by_fkey(name)')
        .isFilter('deleted_at', null)
        .order('created_at', ascending: false)
        .limit(100);
    return [for (final r in rows) CalcStudy.fromMap(r)];
  }

  Future<CalcStudy> saveStudy({
    String? clientId,
    String? parentId,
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
    final row = await _db.from('calc_studies').insert({
      'client_id': clientId,
      'parent_id': parentId,
      'kind': kind,
      'title': title,
      'inputs': inputs,
      'results': results,
      'estimated': estimated,
      'rule_versions': {'set': rules.version, 'rules': versions},
      'created_by': _db.auth.currentUser!.id,
    }).select('id, kind, title, inputs, results, estimated, created_at, client_id, rule_versions, serial_year, serial_no, revision, '
        'client:clients(name), author:profiles!calc_studies_created_by_fkey(name)').single();
    return CalcStudy.fromMap(row);
  }

  /// العملاء للربط الاختياري بالدراسة.
  Future<List<(String, String)>> clients() async {
    final rows = await _db.from('clients').select('id, name').isFilter('deleted_at', null).order('name').limit(500);
    return [for (final r in rows) (r['id'] as String, (r['name'] ?? '') as String)];
  }

  // ---------------- إدارة القواعد ----------------
  Future<List<RuleRow>> ruleRows() async {
    final rows = await _db
        .from('calc_rules')
        .select('code, value, unit, label, pages, status, version, updated_at, approved_at, '
            'proposer:profiles!calc_rules_proposed_by_fkey(name), approver:profiles!calc_rules_approved_by_fkey(name)')
        .order('code');
    return [for (final r in rows) RuleRow.fromMap(r)];
  }

  Future<void> proposeRule(String code, {required double value, required String pages}) =>
      _db.from('calc_rules').update({'value': value, 'pages': pages}).eq('code', code);

  Future<void> setRuleStatus(String code, RuleStatus status) =>
      _db.from('calc_rules').update({'status': status.db}).eq('code', code);

  Future<List<Map<String, dynamic>>> auditEvents() async {
    final rows = await _db
        .from('calc_audit_events')
        .select('entity, entity_id, action, after, created_at, actor:profiles!calc_audit_events_actor_fkey(name)')
        .order('created_at', ascending: false)
        .limit(60);
    return [for (final r in rows) Map<String, dynamic>.from(r)];
  }

  /// ربط الدراسة بعميل أو فكها (null).
  Future<void> setStudyClient(String id, String? clientId) =>
      _db.from('calc_studies').update({'client_id': clientId}).eq('id', id);

  Future<void> deleteStudy(String id) => _db
      .from('calc_studies')
      .update({'deleted_at': DateTime.now().toUtc().toIso8601String()}).eq('id', id);
}

/// قاعدة كما هي في الخادم، لشاشة الإدارة.
class RuleRow {
  const RuleRow({
    required this.code,
    required this.value,
    required this.unit,
    required this.label,
    required this.pages,
    required this.status,
    required this.version,
    this.proposer,
    this.approver,
    this.approvedAt,
  });
  final String code;
  final double value;
  final String unit;
  final String label;
  final String pages;
  final RuleStatus status;
  final int version;
  final String? proposer;
  final String? approver;
  final DateTime? approvedAt;

  factory RuleRow.fromMap(Map<String, dynamic> m) => RuleRow(
        code: m['code'] as String,
        value: (m['value'] as num).toDouble(),
        unit: (m['unit'] ?? '') as String,
        label: (m['label'] ?? '') as String,
        pages: (m['pages'] ?? '') as String,
        status: RuleStatus.from(m['status'] as String?),
        version: (m['version'] as num?)?.toInt() ?? 1,
        proposer: (m['proposer'] as Map?)?['name'] as String?,
        approver: (m['approver'] as Map?)?['name'] as String?,
        approvedAt: m['approved_at'] == null ? null : DateTime.parse(m['approved_at'] as String).toLocal(),
      );
}

final calculatorRepoProvider = Provider((_) => CalculatorRepository());
final calcRulesProvider = FutureProvider<LoadedRules>((ref) => ref.watch(calculatorRepoProvider).rules());
final calcStudiesProvider = FutureProvider<List<CalcStudy>>((ref) => ref.watch(calculatorRepoProvider).studies());
final calcClientsProvider = FutureProvider<List<(String, String)>>((ref) => ref.watch(calculatorRepoProvider).clients());
final calcRuleRowsProvider = FutureProvider<List<RuleRow>>((ref) => ref.watch(calculatorRepoProvider).ruleRows());
final calcAuditProvider = FutureProvider<List<Map<String, dynamic>>>((ref) => ref.watch(calculatorRepoProvider).auditEvents());
