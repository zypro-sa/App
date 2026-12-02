import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/i18n.dart';
import '../../core/theme.dart';
import '../../widgets/common.dart';
import '../../widgets/forms.dart';
import 'marketing_data.dart';

const maxPostServices = 6;

/// اختيار خدمات المنشور: الجهة/القسم › التصنيف الرئيسي › الفرعي › الخدمة (مثل باحث المتجر)
Future<List<int>?> pickServices(BuildContext context, List<int> selected) =>
    showFormSheet<List<int>>(context, _ServicePicker(initial: selected));

class _ServicePicker extends ConsumerStatefulWidget {
  const _ServicePicker({required this.initial});
  final List<int> initial;

  @override
  ConsumerState<_ServicePicker> createState() => _ServicePickerState();
}

class _ServicePickerState extends ConsumerState<_ServicePicker> {
  late final List<int> _sel = [...widget.initial];
  String? _l1, _l2, _l3;
  String _q = '';

  List<String> _distinct(Iterable<String> v) {
    final out = <String>[];
    for (final x in v) {
      if (!out.contains(x)) out.add(x);
    }
    return out;
  }

  Widget _drop(String label, String? value, List<String> items, ValueChanged<String?> onChanged) => Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: DropdownButtonFormField<String>(
          isExpanded: true,
          // ignore: deprecated_member_use
          value: value,
          decoration: InputDecoration(labelText: label),
          items: [
            DropdownMenuItem<String>(value: null, child: Text(tr('الكل'), style: TextStyle(color: AppColors.muted))),
            for (final i in items) DropdownMenuItem(value: i, child: Text(i, overflow: TextOverflow.ellipsis)),
          ],
          onChanged: onChanged,
        ),
      );

  @override
  Widget build(BuildContext context) {
    final tree = ref.watch(servicesTreeProvider);
    return SheetBody(
      title: tr('اختر الخدمات'),
      submitLabel: tr('تم ({0})', [_sel.length]),
      onSubmit: () => Navigator.pop(context, _sel),
      children: [
        AsyncBody<List<ServiceNode>>(
          value: tree,
          builder: (all) {
            String lv(ServiceNode n, int i) => n.levels.length > i ? n.levels[i] : '';
            final l1s = _distinct(all.map((n) => lv(n, 0)));
            final inL1 = _l1 == null ? all : all.where((n) => lv(n, 0) == _l1).toList();
            final l2s = _distinct(inL1.map((n) => lv(n, 1)).where((x) => x.isNotEmpty));
            final inL2 = _l2 == null ? inL1 : inL1.where((n) => lv(n, 1) == _l2).toList();
            final l3s = _distinct(inL2.map((n) => lv(n, 2)).where((x) => x.isNotEmpty));
            final inL3 = _l3 == null ? inL2 : inL2.where((n) => lv(n, 2) == _l3).toList();
            final words = _q.split(RegExp(r'\s+')).where((w) => w.isNotEmpty).toList();
            final list = (words.isEmpty ? inL3 : all)
                .where((n) => words.every((w) => '${n.ar} ${n.en} ${n.path.join(' ')}'.toLowerCase().contains(w.toLowerCase())))
                .toList();
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                TextField(
                  decoration: InputDecoration(prefixIcon: const Icon(Icons.search), hintText: tr('ابحث باسم الخدمة')),
                  onChanged: (v) => setState(() => _q = v.trim()),
                ),
                const SizedBox(height: 10),
                if (words.isEmpty) ...[
                  _drop(tr('الجهة / القسم'), _l1, l1s, (v) => setState(() {
                        _l1 = v;
                        _l2 = null;
                        _l3 = null;
                      })),
                  if (_l1 != null && l2s.isNotEmpty)
                    _drop(tr('التصنيف الرئيسي'), _l2, l2s, (v) => setState(() {
                          _l2 = v;
                          _l3 = null;
                        })),
                  if (_l2 != null && l3s.isNotEmpty) _drop(tr('التصنيف الفرعي'), _l3, l3s, (v) => setState(() => _l3 = v)),
                ],
                Text(tr('حتى {0} خدمات في المنشور الواحد', [maxPostServices]), style: TextStyle(fontSize: 12, color: AppColors.muted)),
                const SizedBox(height: 6),
                if (list.isEmpty) EmptyState(tr('لا توجد نتائج')),
                for (final n in list.take(80))
                  CheckboxListTile(
                    contentPadding: EdgeInsets.zero,
                    controlAffinity: ListTileControlAffinity.leading,
                    value: _sel.contains(n.id),
                    title: Text(n.name, style: const TextStyle(fontSize: 14, height: 1.4)),
                    subtitle: Text(n.levels.join(' › '), style: TextStyle(fontSize: 11, color: AppColors.muted)),
                    onChanged: (v) => setState(() {
                      if (v == true) {
                        if (_sel.length >= maxPostServices) {
                          showSnack(context, tr('حتى {0} خدمات في المنشور الواحد', [maxPostServices]));
                          return;
                        }
                        _sel.add(n.id);
                      } else {
                        _sel.remove(n.id);
                      }
                    }),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }
}
