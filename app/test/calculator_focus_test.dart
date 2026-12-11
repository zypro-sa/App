import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:personal_assistant/features/calculator/calc_widgets.dart';
import 'package:personal_assistant/widgets/common.dart';

/// ظهور النتيجة أو حقل جديد قبل الحقل أثناء الكتابة لا يُفقده المؤشر.
void main() {
  testWidgets('الحقل يحتفظ بالمؤشر عند ظهور النتيجة وحقل قبله', (tester) async {
    final a = TextEditingController();
    final b = TextEditingController();
    final extra = TextEditingController();
    await tester.pumpWidget(MaterialApp(
      home: Scaffold(
        body: StatefulBuilder(builder: (context, setState) {
          final show = b.text.isNotEmpty;
          return ListView(children: [
            if (show) const Text('النتيجة'),
            CardBox(
              key: const ValueKey('calc-form'),
              child: FieldGrid([
                NumField(a, 'أ'),
                if (show) NumField(extra, 'إضافي'),
                NumField(b, 'ب', onChanged: () => setState(() {})),
              ]),
            ),
          ]);
        }),
      ),
    ));
    await tester.tap(find.widgetWithText(TextField, 'ب'));
    await tester.pump();
    await tester.enterText(find.widgetWithText(TextField, 'ب'), '5');
    await tester.pump();
    expect(find.text('النتيجة'), findsOneWidget);
    final editable = tester.state<EditableTextState>(find.descendant(
      of: find.widgetWithText(TextField, 'ب'),
      matching: find.byType(EditableText),
    ));
    expect(editable.widget.focusNode.hasFocus, isTrue);
    expect(b.text, '5');
  });
}
