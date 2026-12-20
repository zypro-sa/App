import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';

/// صور التوقيع والختم (bucket خاص: signatures)
/// كل رفع ملف جديد لا يُستبدل، فالمستندات الصادرة تبقى بالتوقيع الذي صدرت به.
class SignAssets {
  SignAssets._();
  static const bucket = 'signatures';
  static SupabaseClient get _db => Supabase.instance.client;
  static final Map<String, Uint8List> _cache = {};

  static Future<Uint8List?> load(String? path) async {
    if (path == null || path.isEmpty) return null;
    final hit = _cache[path];
    if (hit != null) return hit;
    try {
      final b = await _db.storage.from(bucket).download(path);
      _cache[path] = b;
      return b;
    } catch (_) {
      return null;
    }
  }

  static String _ext(String mime) => mime.contains('png') ? 'png' : (mime.contains('webp') ? 'webp' : 'jpg');

  static Future<String> _upload(String folder, String name, Uint8List bytes, String mime) async {
    final path = '$folder/$name-${DateTime.now().millisecondsSinceEpoch}.${_ext(mime)}';
    await _db.storage.from(bucket).uploadBinary(path, bytes, fileOptions: FileOptions(contentType: mime));
    _cache[path] = bytes;
    return path;
  }

  /// صورة توقيع العضو الحالي
  static Future<void> uploadMySignature(Uint8List bytes, String mime) async {
    final uid = _db.auth.currentUser!.id;
    final path = await _upload(uid, 'signature', bytes, mime);
    await _db.from('profiles').update({'signature_path': path}).eq('id', uid);
  }

  static Future<void> removeMySignature() async {
    final uid = _db.auth.currentUser!.id;
    await _db.from('profiles').update({'signature_path': null}).eq('id', uid);
  }

  static Future<String?> stampPath() async {
    final row = await _db.from('org_settings').select('stamp_path').eq('id', 1).maybeSingle();
    return row?['stamp_path'] as String?;
  }

  /// ختم الشركة (المالك فقط)
  static Future<void> uploadStamp(Uint8List bytes, String mime) async {
    final path = await _upload('stamp', 'stamp', bytes, mime);
    await _db.from('org_settings').update({'stamp_path': path, 'updated_at': DateTime.now().toUtc().toIso8601String()}).eq('id', 1);
  }

  static Future<void> removeStamp() =>
      _db.from('org_settings').update({'stamp_path': null, 'updated_at': DateTime.now().toUtc().toIso8601String()}).eq('id', 1);
}

final stampPathProvider = FutureProvider<String?>((ref) => SignAssets.stampPath());
final signAssetProvider = FutureProvider.family<Uint8List?, String>((ref, path) => SignAssets.load(path));

/// نافذة عرض صورة التوقيع/الختم ورفعها
class SignImageSheet extends ConsumerStatefulWidget {
  const SignImageSheet({
    super.key,
    required this.title,
    required this.hint,
    required this.path,
    required this.onUpload,
    required this.onRemove,
  });
  final String title;
  final String hint;
  final String? path;
  final Future<void> Function(Uint8List bytes, String mime) onUpload;
  final Future<void> Function() onRemove;

  @override
  ConsumerState<SignImageSheet> createState() => _SignImageSheetState();
}

class _SignImageSheetState extends ConsumerState<SignImageSheet> {
  bool _busy = false;
  Uint8List? _picked;

  Future<void> _pick() async {
    final XFile? x;
    try {
      x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 1200, maxHeight: 1200);
    } catch (e) {
      if (mounted) showSnack(context, tr('تعذّر فتح الصور: {0}', [e]));
      return;
    }
    if (x == null || !mounted) return;
    final bytes = await x.readAsBytes();
    if (bytes.length > 3 * 1024 * 1024) {
      if (mounted) showSnack(context, tr('الصورة أكبر من ٣ ميجابايت'));
      return;
    }
    setState(() {
      _busy = true;
      _picked = bytes;
    });
    try {
      await widget.onUpload(bytes, x.mimeType ?? (x.name.toLowerCase().endsWith('.png') ? 'image/png' : 'image/jpeg'));
      if (mounted) {
        final m = ScaffoldMessenger.of(context);
        Navigator.pop(context, true);
        m.showSnackBar(SnackBar(content: Text(tr('حُفظت الصورة'))));
      }
    } catch (e) {
      if (mounted) showSnack(context, tr('تعذّر رفع الصورة: {0}', ['$e'.replaceFirst('Exception: ', '')]));
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final current = widget.path == null ? null : ref.watch(signAssetProvider(widget.path!));
    final Uint8List? img = _picked ?? current?.valueOrNull;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(widget.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
        const SizedBox(height: 12),
        Container(
          height: 150,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.divider),
          ),
          child: img != null
              ? Padding(padding: const EdgeInsets.all(12), child: Image.memory(img, fit: BoxFit.contain))
              : (current?.isLoading ?? false)
                  ? const CircularProgressIndicator()
                  : Text(tr('لا توجد صورة'), style: TextStyle(color: AppColors.muted)),
        ),
        const SizedBox(height: 8),
        Text(widget.hint, style: TextStyle(fontSize: 12, color: AppColors.muted, height: 1.5)),
        const SizedBox(height: 14),
        FilledButton.icon(
          onPressed: _busy ? null : _pick,
          icon: _busy
              ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
              : const Icon(Icons.upload_outlined),
          label: Text(widget.path == null ? tr('رفع صورة') : tr('استبدال الصورة')),
        ),
        if (widget.path != null)
          TextButton(
            onPressed: _busy
                ? null
                : () async {
                    setState(() => _busy = true);
                    try {
                      await widget.onRemove();
                      if (context.mounted) Navigator.pop(context, true);
                    } catch (e) {
                      if (context.mounted) showSnack(context, '$e');
                    } finally {
                      if (mounted) setState(() => _busy = false);
                    }
                  },
            child: Text(tr('إزالة'), style: TextStyle(color: AppColors.urgent)),
          ),
      ]),
    );
  }
}

Future<bool?> openSignImageSheet(BuildContext context, SignImageSheet sheet) => showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      backgroundColor: AppColors.surface,
      builder: (_) => sheet,
    );
