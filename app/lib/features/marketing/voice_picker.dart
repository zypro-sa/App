import 'package:flutter/material.dart';

import '../../core/i18n.dart';
import '../../core/theme.dart';
import 'marketing_data.dart';

/// اختيار صوت المعلّق من أصوات حساب ElevenLabs.
/// القيمة الفارغة تعني الصوت الافتراضي (فهد). أصواتك المضافة في My Voices تظهر أولًا.
class VoicePicker extends StatefulWidget {
  const VoicePicker({super.key, required this.value, required this.onChanged});

  final String value;
  final ValueChanged<String> onChanged;

  @override
  State<VoicePicker> createState() => _VoicePickerState();
}

class _VoicePickerState extends State<VoicePicker> {
  late Future<({List<TtsVoice> voices, String defaultSaudi})> _future = MarketingRepository().ttsVoices();

  void _reload() => setState(() => _future = MarketingRepository().ttsVoices(force: true));

  @override
  Widget build(BuildContext context) {
    return FutureBuilder<({List<TtsVoice> voices, String defaultSaudi})>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState != ConnectionState.done) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 12),
            child: LinearProgressIndicator(),
          );
        }
        if (snap.hasError) {
          return Row(children: [
            Expanded(
              child: Text('${snap.error}'.replaceFirst('Exception: ', ''), style: TextStyle(fontSize: 12, color: AppColors.muted)),
            ),
            TextButton(onPressed: _reload, child: Text(tr('إعادة المحاولة'))),
          ]);
        }
        final data = snap.data!;
        final mine = data.voices.where((v) => !v.premade).toList();
        final premade = data.voices.where((v) => v.premade).toList();
        // القيمة المحفوظة قد تكون لصوت حُذف من الحساب: نرجع للافتراضي
        final ids = {for (final v in data.voices) v.id};
        final current = widget.value.isNotEmpty && ids.contains(widget.value) && widget.value != data.defaultSaudi ? widget.value : '';
        return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
              child: DropdownButtonFormField<String>(
                initialValue: current,
                isExpanded: true,
                decoration: InputDecoration(labelText: tr('صوت المعلّق')),
                items: [
                  DropdownMenuItem(value: '', child: Text(tr('فهد · الافتراضي'), overflow: TextOverflow.ellipsis)),
                  for (final v in mine)
                    if (v.id != data.defaultSaudi) DropdownMenuItem(value: v.id, child: Text(v.label, overflow: TextOverflow.ellipsis)),
                  for (final v in premade) DropdownMenuItem(value: v.id, child: Text('${v.label} · ${tr('جاهز')}', overflow: TextOverflow.ellipsis)),
                ],
                onChanged: (v) => widget.onChanged(v ?? ''),
              ),
            ),
            IconButton(tooltip: tr('تحديث القائمة'), onPressed: _reload, icon: const Icon(Icons.refresh)),
          ]),
          const SizedBox(height: 4),
          Text(
            tr('لإضافة صوت: افتح Voice Library في ElevenLabs واضغط Add to My Voices، ثم حدّث القائمة.'),
            style: TextStyle(fontSize: 12, color: AppColors.muted),
          ),
        ]);
      },
    );
  }
}
