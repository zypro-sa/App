import 'dart:typed_data';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'document_models.dart';

const _select = '*, clients(name), requests(number, title)';

class DocumentRepository {
  SupabaseClient get _db => Supabase.instance.client;

  Future<List<Doc>> documents({String? clientId}) async {
    var q = _db.from('documents').select(_select).isFilter('deleted_at', null);
    if (clientId != null) q = q.eq('client_id', clientId);
    final rows = await q.order('updated_at', ascending: false).limit(500);
    return (rows as List).map((r) => Doc.fromMap(Map<String, dynamic>.from(r as Map))).toList();
  }

  Future<Doc> document(String id) async {
    final r = await _db.from('documents').select(_select).eq('id', id).single();
    return Doc.fromMap(Map<String, dynamic>.from(r));
  }

  /// نسخ المستند نفسه برقمه (الأصل وما بعده)
  Future<List<Doc>> versions(String id, {String? parentId, String? ref}) async {
    if (ref == null && parentId == null) return const [];
    final rootId = parentId ?? id;
    final rows = await _db
        .from('documents')
        .select(_select)
        .or('id.eq.$rootId,parent_id.eq.$rootId')
        .isFilter('deleted_at', null)
        .order('revision');
    return (rows as List).map((r) => Doc.fromMap(Map<String, dynamic>.from(r as Map))).toList();
  }

  Future<Doc> save(Doc d) async {
    final row = d.toRow();
    final res = d.id == null
        ? await _db.from('documents').insert({...row, if (d.parentId != null) 'parent_id': d.parentId}).select(_select).single()
        : await _db.from('documents').update(row).eq('id', d.id!).select(_select).single();
    return Doc.fromMap(Map<String, dynamic>.from(res));
  }

  Future<Doc> setStatus(String id, DocStatus status, {Map<String, dynamic> extra = const {}}) async {
    final res = await _db.from('documents').update({'status': status.db, ...extra}).eq('id', id).select(_select).single();
    return Doc.fromMap(Map<String, dynamic>.from(res));
  }

  Future<void> deleteDraft(String id) =>
      _db.from('documents').update({'deleted_at': DateTime.now().toUtc().toIso8601String()}).eq('id', id);

  /// الحفظ بالتوقيع: يأخذ المستند رقمه الصادر، ويُحفظ اسم الموقّع وصفته (والإنجليزية مترجمة للمستند الإنجليزي)
  Future<Doc> signAndIssue(Doc d, {String? nameAr, String? titleAr, String? nameEn, String? titleEn}) =>
      setStatus(d.id!, DocStatus.issued, extra: {
        if (nameAr != null) 'signer_name': nameAr,
        if (titleAr != null) 'signer_title': titleAr,
        if (nameEn != null) 'signer_name_en': nameEn,
        if (titleEn != null) 'signer_title_en': titleEn,
      });

  Future<List<DocAnnotation>> annotations(String docId) async {
    final rows = await _db
        .from('document_annotations')
        .select('id, body, created_at, author:profiles(name, job_title)')
        .eq('document_id', docId)
        .order('created_at');
    return (rows as List).map((r) => DocAnnotation.fromMap(Map<String, dynamic>.from(r as Map))).toList();
  }

  Future<void> addAnnotation(String docId, String body) =>
      _db.from('document_annotations').insert({'document_id': docId, 'body': body.trim()});

  /// نسخة جديدة من مستند صادر: مسودة بنفس الرقم ولاحقة جديدة
  Future<Doc> newVersion(Doc d) async {
    final rootId = d.parentId ?? d.id!;
    final copy = Doc(
      kind: d.kind,
      lang: d.lang,
      title: d.title,
      subject: d.subject,
      clientId: d.clientId,
      requestId: d.requestId,
      content: Map<String, dynamic>.from(d.content),
      contractStart: d.contractStart,
      contractEnd: d.contractEnd,
      contractValue: d.contractValue,
      renewalNoticeDays: d.renewalNoticeDays,
      renewalNotice: d.renewalNotice,
      signerId: d.signerId,
      parentId: rootId,
    );
    return save(copy);
  }

  /// رفع النسخة الموقعة من العقد
  Future<Doc> addSignedFile(Doc d, Uint8List bytes, String name, String mime) async {
    final ext = name.contains('.') ? name.split('.').last.toLowerCase() : (mime.contains('pdf') ? 'pdf' : 'jpg');
    final path = '${d.id}/signed-${DateTime.now().millisecondsSinceEpoch}.$ext';
    await _db.storage.from('documents').uploadBinary(path, bytes, fileOptions: FileOptions(contentType: mime));
    final files = [...d.signedFiles.map((e) => e.toJson()), SignedFile(path, name, mime).toJson()];
    final res = await _db.from('documents').update({'signed_files': files}).eq('id', d.id!).select(_select).single();
    return Doc.fromMap(Map<String, dynamic>.from(res));
  }

  Future<Uint8List> downloadSigned(SignedFile f) => _db.storage.from('documents').download(f.path);

  /// شعار العميل وبيانات «مقدم إلى» من آخر مستند له بنفس اللغة
  Future<ReportContent?> lastReportFor(String clientId, String lang) async {
    final rows = await _db
        .from('documents')
        .select('content')
        .eq('client_id', clientId)
        .eq('lang', lang)
        .inFilter('kind', ['report', 'study'])
        .isFilter('deleted_at', null)
        .order('updated_at', ascending: false)
        .limit(1);
    final list = rows as List;
    if (list.isEmpty) return null;
    return ReportContent.fromJson(Map<String, dynamic>.from((list.first as Map)['content'] as Map));
  }
}

final documentRepositoryProvider = Provider((_) => DocumentRepository());

final documentsProvider = FutureProvider<List<Doc>>((ref) => ref.watch(documentRepositoryProvider).documents());

final clientDocumentsProvider = FutureProvider.family<List<Doc>, String>(
  (ref, clientId) => ref.watch(documentRepositoryProvider).documents(clientId: clientId),
);

final documentAnnotationsProvider = FutureProvider.family<List<DocAnnotation>, String>(
  (ref, id) => ref.watch(documentRepositoryProvider).annotations(id),
);

final documentProvider = FutureProvider.family<Doc, String>(
  (ref, id) => ref.watch(documentRepositoryProvider).document(id),
);

void refreshDocuments(WidgetRef ref, {String? id, String? clientId}) {
  ref.invalidate(documentsProvider);
  if (id != null) ref.invalidate(documentProvider(id));
  if (clientId != null) ref.invalidate(clientDocumentsProvider(clientId));
}
