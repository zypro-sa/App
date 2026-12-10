// شكل الأرض غير المنتظم: المساحة والمساحة داخل الارتدادات من رؤوس المضلع.
// لا تُستخدم معادلة المستطيل (وثيقة المتطلبات، القسم 01).
import 'dart:math' as math;

class Pt {
  const Pt(this.x, this.y);
  final double x;
  final double y;
  Map<String, dynamic> toJson() => {'x': x, 'y': y};
  factory Pt.fromJson(Map<String, dynamic> m) => Pt((m['x'] as num).toDouble(), (m['y'] as num).toDouble());
}

double _signedArea(List<Pt> p) {
  var s = 0.0;
  for (var i = 0; i < p.length; i++) {
    final a = p[i], b = p[(i + 1) % p.length];
    s += a.x * b.y - b.x * a.y;
  }
  return s / 2;
}

/// مساحة المضلع (صيغة شوليس).
double polygonArea(List<Pt> p) => p.length < 3 ? 0 : _signedArea(p).abs();

/// طول كل ضلع (الضلع i من الرأس i إلى التالي).
List<double> edgeLengths(List<Pt> p) => [
      for (var i = 0; i < p.length; i++)
        _dist(p[i], p[(i + 1) % p.length]),
    ];

double _dist(Pt a, Pt b) {
  final dx = b.x - a.x, dy = b.y - a.y;
  return math.sqrt(dx * dx + dy * dy);
}

/// هل المضلع محدّب (بلا زوايا داخلة)؟
bool isConvex(List<Pt> p) {
  if (p.length < 3) return false;
  var sign = 0;
  for (var i = 0; i < p.length; i++) {
    final a = p[i], b = p[(i + 1) % p.length], c = p[(i + 2) % p.length];
    final cross = (b.x - a.x) * (c.y - b.y) - (b.y - a.y) * (c.x - b.x);
    if (cross.abs() < 1e-9) continue;
    final s = cross > 0 ? 1 : -1;
    if (sign == 0) {
      sign = s;
    } else if (s != sign) {
      return false;
    }
  }
  return sign != 0;
}

/// المساحة داخل الارتدادات: يُزاح كل ضلع للداخل بمقدار ارتداده.
/// تعمل بدقة للمضلعات المحدبة فقط، وتعيد null لغيرها (يُدخل المستخدم المساحة يدويًا).
double? insetArea(List<Pt> pts, List<double> setbacks) {
  if (pts.length < 3 || setbacks.length != pts.length || !isConvex(pts)) return null;
  if (setbacks.any((d) => d < 0)) return null;
  final ccw = _signedArea(pts) > 0;
  var poly = List<Pt>.of(pts);
  for (var i = 0; i < pts.length; i++) {
    final a = pts[i], b = pts[(i + 1) % pts.length];
    final len = _dist(a, b);
    if (len == 0) continue;
    // العمودي نحو الداخل: يسار الضلع للمضلع عكس عقارب الساعة
    final nx = (ccw ? -(b.y - a.y) : (b.y - a.y)) / len;
    final ny = (ccw ? (b.x - a.x) : -(b.x - a.x)) / len;
    double f(Pt p) => (p.x - a.x) * nx + (p.y - a.y) * ny - setbacks[i];
    poly = _clip(poly, f);
    if (poly.length < 3) return 0;
  }
  return polygonArea(poly);
}

/// قص المضلع بنصف المستوى f(p) >= 0 (ساذرلاند–هودجمان).
List<Pt> _clip(List<Pt> poly, double Function(Pt) f) {
  final out = <Pt>[];
  for (var i = 0; i < poly.length; i++) {
    final cur = poly[i], nxt = poly[(i + 1) % poly.length];
    final fc = f(cur), fn = f(nxt);
    if (fc >= 0) out.add(cur);
    if ((fc >= 0) != (fn >= 0)) {
      final t = fc / (fc - fn);
      out.add(Pt(cur.x + t * (nxt.x - cur.x), cur.y + t * (nxt.y - cur.y)));
    }
  }
  return out;
}
