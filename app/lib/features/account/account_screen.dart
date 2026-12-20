import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:image_picker/image_picker.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../core/i18n.dart';
import '../documents/sign_assets.dart';
import '../../core/security.dart';
import '../../core/web/web_tools.dart';
import '../auth/lock_screen.dart';
import '../../core/theme.dart';
import '../../data/models.dart';
import '../../data/repository.dart';
import '../../data/section_repository.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart';

/// حسابي: الصورة والاسم والجوال والبريد وكلمة المرور.
class AccountScreen extends ConsumerStatefulWidget {
  const AccountScreen({super.key});

  @override
  ConsumerState<AccountScreen> createState() => _AccountScreenState();
}

class _AccountScreenState extends ConsumerState<AccountScreen> {
  bool _uploading = false;

  void _refresh() {
    ref.invalidate(profileProvider);
    ref.invalidate(teamMembersProvider);
    ref.invalidate(teamProvider);
  }

  Future<void> _pickPhoto() async {
    final XFile? x;
    try {
      x = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 512, maxHeight: 512, imageQuality: 85);
    } catch (e) {
      if (mounted) showSnack(context, tr('تعذّر فتح الصور: {0}', [e]));
      return;
    }
    if (x == null || !mounted) return;
    setState(() => _uploading = true);
    try {
      final bytes = await x.readAsBytes();
      if (bytes.length > 3 * 1024 * 1024) throw Exception(tr('الصورة أكبر من ٣ ميجابايت'));
      await ref.read(sectionRepoProvider).uploadMyAvatar(bytes, x.mimeType ?? 'image/jpeg');
      _refresh();
      if (mounted) showSnack(context, tr('تم تحديث الصورة'));
    } catch (e) {
      if (mounted) showSnack(context, tr('تعذّر رفع الصورة: {0}', ['$e'.replaceFirst('Exception: ', '')]));
    } finally {
      if (mounted) setState(() => _uploading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final profile = ref.watch(profileProvider);
    final repo = ref.read(sectionRepoProvider);

    return Scaffold(
      appBar: AppBar(title: Text(tr('حسابي')), centerTitle: true),
      body: AsyncBody<Profile?>(
        value: profile,
        onRetry: () => ref.invalidate(profileProvider),
        builder: (p) {
          if (p == null) return EmptyState(tr('تعذّر تحميل الحساب'));
          return ListView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 100),
            children: [
              Center(
                child: Stack(
                  children: [
                    Avatar(p.initial, size: 96, radius: 30, fg: AppColors.accent, bg: AppColors.hero, imageUrl: p.avatarUrl),
                    if (_uploading)
                      const Positioned.fill(child: Center(child: CircularProgressIndicator())),
                  ],
                ),
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  TextButton.icon(
                    onPressed: _uploading ? null : _pickPhoto,
                    icon: const Icon(Icons.photo_camera_outlined, size: 18),
                    label: Text(p.avatarUrl == null ? tr('إضافة صورة') : tr('تغيير الصورة')),
                  ),
                  if (p.avatarUrl != null)
                    TextButton(
                      onPressed: _uploading
                          ? null
                          : () async {
                              if (await runAction(context, repo.removeMyAvatar, success: tr('أُزيلت الصورة'))) _refresh();
                            },
                      child: Text(tr('إزالة'), style: TextStyle(color: AppColors.urgent)),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              FormCard(children: [
                FormRow(
                  label: tr('الاسم'),
                  value: p.name,
                  onTap: () async {
                    final v = await promptText(context, tr('الاسم'), initial: p.name);
                    if (v == null || v.trim().isEmpty || !context.mounted) return;
                    if (await runAction(context, () => repo.updateMyProfile(name: v), success: tr('حُفظ التعديل'))) _refresh();
                  },
                ),
                FormRow(
                  label: tr('الجوال'),
                  value: p.phone ?? tr('أضف رقمك'),
                  muted: p.phone == null,
                  onTap: () async {
                    final v = await promptText(context, tr('الجوال'), initial: p.phone ?? '');
                    if (v == null || !context.mounted) return;
                    if (await runAction(context, () => repo.updateMyProfile(phone: v), success: tr('حُفظ التعديل'))) _refresh();
                  },
                ),
                FormRow(
                  label: tr('البريد الإلكتروني'),
                  value: p.email ?? '—',
                  onTap: () => showFormSheet(context, _ChangeEmailSheet(current: p.email ?? '')),
                ),
                FormRow(
                  label: tr('المسمى الوظيفي'),
                  value: p.jobTitle ?? (p.role == UserRole.owner ? tr('أضف مسماك الوظيفي') : '—'),
                  muted: p.jobTitle == null,
                  // المالك يحدد مسماه بنفسه؛ بقية الأعضاء يحدده لهم المالك
                  onTap: p.role != UserRole.owner
                      ? null
                      : () async {
                          final v = await promptText(context, tr('المسمى الوظيفي'), initial: p.jobTitle ?? '');
                          if (v == null || !context.mounted) return;
                          if (await runAction(context, () => repo.adminUpdateMember(p.id, jobTitle: v.trim()),
                              success: tr('حُفظ التعديل'))) {
                            _refresh();
                          }
                        },
                ),
                FormRow(label: tr('الدور'), value: p.role.label),
              ]),
              if (p.role != UserRole.owner) ...[
                const SizedBox(height: 6),
                Text(tr('المسمى الوظيفي والدور يحددهما المالك'), style: TextStyle(fontSize: 12, color: AppColors.muted)),
              ],
              const SizedBox(height: 18),
              SectionHeader(tr('اسمي وتوقيعي في المستندات')),
              FormCard(children: [
                FormRow(
                  label: tr('الاسم الكامل (عربي)'),
                  value: (p.fullNameAr ?? '').isEmpty ? tr('أضف اسمك الكامل') : p.fullNameAr!,
                  muted: (p.fullNameAr ?? '').isEmpty,
                  onTap: () async {
                    final v = await promptText(context, tr('الاسم الكامل (عربي)'), initial: p.fullNameAr ?? '');
                    if (v == null || !context.mounted) return;
                    if (await runAction(context, () => repo.updateMyProfile(fullNameAr: v), success: tr('حُفظ التعديل'))) _refresh();
                  },
                ),
                FormRow(
                  label: tr('الاسم الكامل (إنجليزي)'),
                  value: (p.fullNameEn ?? '').isEmpty ? tr('أضف اسمك الكامل') : p.fullNameEn!,
                  muted: (p.fullNameEn ?? '').isEmpty,
                  onTap: () async {
                    final v = await promptText(context, tr('الاسم الكامل (إنجليزي)'), initial: p.fullNameEn ?? '');
                    if (v == null || !context.mounted) return;
                    if (await runAction(context, () => repo.updateMyProfile(fullNameEn: v), success: tr('حُفظ التعديل'))) _refresh();
                  },
                ),
                FormRow(
                  label: tr('صورة التوقيع'),
                  value: p.signaturePath == null ? tr('أضف توقيعك') : tr('مضافة'),
                  muted: p.signaturePath == null,
                  onTap: () async {
                    final changed = await openSignImageSheet(
                      context,
                      SignImageSheet(
                        title: tr('صورة التوقيع'),
                        hint: tr('وقّع على ورقة بيضاء بقلم أزرق أو أسود وصوّرها عن قرب، أو ارفع صورة PNG بخلفية شفافة. تظهر في المستندات التي تحفظها بالتوقيع.'),
                        path: p.signaturePath,
                        onUpload: SignAssets.uploadMySignature,
                        onRemove: SignAssets.removeMySignature,
                      ),
                    );
                    if (changed == true) _refresh();
                  },
                ),
              ]),
              const SizedBox(height: 6),
              Text(tr('يظهر اسمك الكامل وتوقيعك وختم الشركة تلقائيًا في المستندات التي تحفظها بالتوقيع.'),
                  style: TextStyle(fontSize: 12, color: AppColors.muted)),
              const SizedBox(height: 16),
              OutlinedButton.icon(
                onPressed: () => showFormSheet(context, const _ChangePasswordSheet()),
                icon: const Icon(Icons.password),
                label: Text(tr('تغيير كلمة المرور')),
                style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
              ),
              const SizedBox(height: 20),
              _SecurityCard(userId: p.id, email: p.email ?? ''),
            ],
          );
        },
      ),
    );
  }
}

class _ChangeEmailSheet extends ConsumerStatefulWidget {
  const _ChangeEmailSheet({required this.current});
  final String current;

  @override
  ConsumerState<_ChangeEmailSheet> createState() => _ChangeEmailSheetState();
}

class _ChangeEmailSheetState extends ConsumerState<_ChangeEmailSheet> {
  late final _email = TextEditingController(text: widget.current);
  bool _busy = false;

  @override
  void dispose() {
    _email.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    final v = _email.text.trim();
    if (!RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch(v)) {
      showSnack(context, tr('أدخل بريدًا صحيحًا'));
      return;
    }
    if (v.toLowerCase() == widget.current.toLowerCase()) {
      Navigator.pop(context);
      return;
    }
    setState(() => _busy = true);
    final ok = await runAction(context, () => ref.read(sectionRepoProvider).changeMyEmail(v),
        success: tr('أرسلنا رابطَي تأكيد: إلى بريدك الحالي {0} وإلى البريد الجديد {1} · يتغير البريد بعد الضغط على الرابطين', [widget.current, v]));
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return SheetBody(
      title: tr('تغيير البريد الإلكتروني'),
      busy: _busy,
      onSubmit: _save,
      submitLabel: tr('إرسال رابط التأكيد'),
      children: [
        TextField(
          controller: _email,
          autofocus: true,
          keyboardType: TextInputType.emailAddress,
          textDirection: TextDirection.ltr,
          decoration: InputDecoration(labelText: tr('البريد الجديد')),
        ),
        const SizedBox(height: 8),
        Text(tr('للحماية: يصلك رابط تأكيد على البريد الجديد، ويبقى القديم فعّالًا حتى تضغطه.'),
            style: TextStyle(fontSize: 12, color: AppColors.muted)),
      ],
    );
  }
}

class _ChangePasswordSheet extends ConsumerStatefulWidget {
  const _ChangePasswordSheet();

  @override
  ConsumerState<_ChangePasswordSheet> createState() => _ChangePasswordSheetState();
}

class _ChangePasswordSheetState extends ConsumerState<_ChangePasswordSheet> {
  final _p1 = TextEditingController();
  final _p2 = TextEditingController();
  bool _busy = false;
  bool _show = false;

  @override
  void dispose() {
    _p1.dispose();
    _p2.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_p1.text.length < 8) {
      showSnack(context, tr('كلمة المرور يجب أن تكون ٨ أحرف على الأقل'));
      return;
    }
    if (_p1.text != _p2.text) {
      showSnack(context, tr('كلمتا المرور غير متطابقتين'));
      return;
    }
    setState(() => _busy = true);
    final ok = await runAction(context, () => ref.read(sectionRepoProvider).changeMyPassword(_p1.text),
        success: tr('تم تغيير كلمة المرور'));
    if (!mounted) return;
    setState(() => _busy = false);
    if (ok) Navigator.pop(context);
  }

  @override
  Widget build(BuildContext context) {
    return SheetBody(
      title: tr('تغيير كلمة المرور'),
      busy: _busy,
      onSubmit: _save,
      children: [
        TextField(
          controller: _p1,
          autofocus: true,
          obscureText: !_show,
          textDirection: TextDirection.ltr,
          decoration: InputDecoration(
            labelText: tr('كلمة المرور الجديدة'),
            suffixIcon: IconButton(
              icon: Icon(_show ? Icons.visibility_off_outlined : Icons.visibility_outlined),
              onPressed: () => setState(() => _show = !_show),
            ),
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _p2,
          obscureText: !_show,
          textDirection: TextDirection.ltr,
          decoration: InputDecoration(labelText: tr('تأكيد كلمة المرور')),
        ),
      ],
    );
  }
}

/// الأمان على هذا الجهاز: تذكرني، وقفل التطبيق بـ Face ID أو البصمة
class _SecurityCard extends StatefulWidget {
  const _SecurityCard({required this.userId, required this.email});
  final String userId;
  final String email;

  @override
  State<_SecurityCard> createState() => _SecurityCardState();
}

class _SecurityCardState extends State<_SecurityCard> {
  bool? _available;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    bioAvailable().then((v) {
      if (mounted) setState(() => _available = v);
    });
  }

  Future<String?> _askPassword() async {
    final c = TextEditingController();
    final v = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(tr('أدخل كلمة المرور الحالية')),
        content: TextField(
          controller: c,
          autofocus: true,
          obscureText: true,
          textDirection: TextDirection.ltr,
          decoration: InputDecoration(labelText: tr('كلمة المرور')),
          onSubmitted: (t) => Navigator.pop(ctx, t),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: Text(tr('إلغاء'))),
          FilledButton(onPressed: () => Navigator.pop(ctx, c.text), child: Text(tr('متابعة'))),
        ],
      ),
    );
    c.dispose();
    return (v == null || v.isEmpty) ? null : v;
  }

  @override
  Widget build(BuildContext context) {
    final on = AuthPrefs.lockEnabledFor(widget.userId) || AuthPrefs.hasBioLogin;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SectionHeader(tr('الأمان على هذا الجهاز')),
        CardBox(
          radius: 16,
          padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
          child: Column(
            children: [
              SwitchListTile(
                value: on,
                secondary: const Icon(Icons.face_retouching_natural),
                title: Text(tr('الدخول والقفل بـ Face ID أو البصمة')),
                subtitle: Text(
                  _available == false
                      ? tr('غير مدعوم على هذا الجهاز أو المتصفح')
                      : tr('تدخل دون كتابة كلمة المرور، ويُطلب التحقق عند فتح التطبيق وبعد ٥ دقائق في الخلفية'),
                  style: TextStyle(fontSize: 12, color: AppColors.muted),
                ),
                onChanged: _available == false || _busy
                    ? null
                    : (v) async {
                        if (!v) {
                          await AuthPrefs.clearBioLogin();
                          await AuthPrefs.disableLock();
                          if (mounted) setState(() {});
                          return;
                        }
                        final pwd = await _askPassword();
                        if (pwd == null || !mounted) return;
                        setState(() => _busy = true);
                        try {
                          // التأكد من صحة كلمة المرور قبل حفظها
                          await Supabase.instance.client.auth.signInWithPassword(email: widget.email, password: pwd);
                          if (!mounted) return;
                          await enableBioLogin(context, pwd);
                          if (mounted && AuthPrefs.credentialFor(widget.userId) != null) {
                            await enableBioLock(context, quiet: AuthPrefs.hasBioLogin);
                          }
                        } on AuthException catch (_) {
                          if (mounted) showSnack(context, tr('كلمة المرور غير صحيحة'));
                        } finally {
                          if (mounted) setState(() => _busy = false);
                        }
                      },
              ),
              Divider(height: 1, color: AppColors.divider),
              SwitchListTile(
                value: AuthPrefs.remember,
                secondary: const Icon(Icons.how_to_reg_outlined),
                title: Text(tr('تذكرني')),
                subtitle: Text(tr('البقاء مسجّلًا بعد إغلاق التطبيق، وحفظ البريد لتسجيل الدخول'),
                    style: TextStyle(fontSize: 12, color: AppColors.muted)),
                onChanged: (on) async {
                  await AuthPrefs.setRemember(on, widget.email);
                  if (mounted) setState(() {});
                },
              ),
            ],
          ),
        ),
      ],
    );
  }
}
