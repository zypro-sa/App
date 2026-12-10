// نصوص الحاسبة القابلة للترجمة: القوالب عربية بمواضع {0} وتُترجم عند العرض.
import '../../core/i18n.dart';
import 'engine/collective_engine.dart';
import 'engine/rules.dart';

Object? _arg(Object? a) => a is Requirement ? trReq(a) : (a is String ? tr(a) : a);

String trCheck(CalcCheck c) => tr(c.labelAr, [for (final a in c.args) _arg(a)]);
String trCheckDetail(CalcCheck c) => tr(c.detailAr, [for (final a in c.detailArgs) _arg(a)]);
String trReq(Requirement q) => tr(q.labelAr, q.args);

/// اسم الدور: «الدور المتكرر 2» يُترجم بقالب.
String floorName(String n) {
  const prefix = 'الدور المتكرر ';
  return n.startsWith(prefix) ? tr('الدور المتكرر {0}', [n.substring(prefix.length)]) : tr(n);
}
