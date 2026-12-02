import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'marketing_data.dart';

/// ألوان الهوية (ثابتة لا تتغير مع المظهر الداكن، لأنها تُصدَّر صورًا)
class _Brand {
  static const navy = Color(0xFF34343F);
  static const navyDeep = Color(0xFF23232C);
  static const green = Color(0xFF18C894);
  static const greenText = Color(0xFF0B7A57);
  static const mint = Color(0xFFE3F8F0);
  static const ink = Color(0xFF141821);
  static const muted = Color(0xFF5B5E6B);
  static const soft = Color(0xFFD6D8DE);
}

/// التصميم بمقاسه الحقيقي (١٠٨٠ بكسل مثلًا). يُعرض مصغّرًا داخل FittedBox ويُصدَّر كما هو.
class PostArt extends StatelessWidget {
  const PostArt({super.key, required this.post});
  final MarketingPost post;

  @override
  Widget build(BuildContext context) {
    final f = post.format;
    final c = post.content;
    final rtl = post.lang != 'en';
    final s = switch (f) { PostFormat.square => 1.0, PostFormat.story => 1.08, PostFormat.wide => 0.66 };
    final pad = 84.0 * s;

    final dark = post.template == PostTemplate.navy;
    final bg = switch (post.template) { PostTemplate.navy => _Brand.navy, PostTemplate.light => Colors.white, PostTemplate.mint => _Brand.mint };
    final fg = dark ? Colors.white : _Brand.navy;
    final sub = dark ? _Brand.soft : _Brand.muted;
    final markColor = dark ? _Brand.green.withValues(alpha: .16) : _Brand.green.withValues(alpha: .18);

    TextStyle font(double size, {FontWeight w = FontWeight.w400, Color? color, double h = 1.45}) =>
        GoogleFonts.ibmPlexSansArabic(fontSize: size * s, fontWeight: w, color: color ?? fg, height: h, letterSpacing: 0);

    final tag = c.tag.trim().isNotEmpty ? c.tag.trim() : (post.kind == PostKind.update ? (rtl ? 'تحديث نظامي' : 'Regulatory update') : '');
    final bullets = c.bullets.where((b) => b.trim().isNotEmpty).take(f == PostFormat.wide ? 2 : 4).toList();
    final footerText = rtl ? 'zypro.daftra.com  ·  920002001' : 'zypro.daftra.com  ·  +966 920002001';

    return Directionality(
      textDirection: rtl ? TextDirection.rtl : TextDirection.ltr,
      child: SizedBox(
        width: f.w,
        height: f.h,
        child: ClipRect(
          child: Stack(
            children: [
              Positioned.fill(child: ColoredBox(color: bg)),
              if (post.template == PostTemplate.light)
                PositionedDirectional(top: 0, bottom: 0, start: 0, width: 18 * s, child: const ColoredBox(color: _Brand.green)),
              if (dark)
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: RadialGradient(
                        center: rtl ? const Alignment(-1.1, 1.1) : const Alignment(1.1, 1.1),
                        radius: 1.1,
                        colors: [_Brand.green.withValues(alpha: .18), _Brand.navyDeep.withValues(alpha: 0)],
                      ),
                    ),
                  ),
                ),
              // علامة Zypro كبيرة شفافة في الزاوية
              PositionedDirectional(
                end: -f.h * .06,
                bottom: -f.h * .06,
                width: math.min(f.w, f.h) * .62,
                height: math.min(f.w, f.h) * .62,
                child: CustomPaint(painter: _MarkPainter(markColor)),
              ),
              Padding(
                padding: EdgeInsets.all(pad),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (tag.isNotEmpty)
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 26 * s, vertical: 10 * s),
                        decoration: BoxDecoration(
                          color: dark ? _Brand.green.withValues(alpha: .18) : (post.template == PostTemplate.mint ? Colors.white : _Brand.mint),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(tag, style: font(30, w: FontWeight.w600, color: dark ? const Color(0xFF7FE5C4) : _Brand.greenText, h: 1.3)),
                      ),
                    SizedBox(height: (f == PostFormat.story ? 70 : 40) * s),
                    Text(
                      c.headline.trim().isEmpty ? (rtl ? 'العنوان الرئيسي' : 'Headline') : c.headline.trim(),
                      style: font(f == PostFormat.wide ? 86 : 80, w: FontWeight.w700, h: 1.3),
                      maxLines: 3,
                      overflow: TextOverflow.ellipsis,
                    ),
                    if (c.subline.trim().isNotEmpty) ...[
                      SizedBox(height: 22 * s),
                      Text(c.subline.trim(), style: font(f == PostFormat.wide ? 40 : 38, color: sub, h: 1.6), maxLines: 3, overflow: TextOverflow.ellipsis),
                    ],
                    if (bullets.isNotEmpty) ...[
                      SizedBox(height: (f == PostFormat.story ? 60 : 38) * s),
                      for (final b in bullets)
                        Padding(
                          padding: EdgeInsets.only(bottom: 18 * s),
                          child: Row(
                            children: [
                              Container(
                                width: 44 * s,
                                height: 44 * s,
                                decoration: const BoxDecoration(color: _Brand.green, shape: BoxShape.circle),
                                child: Icon(Icons.check_rounded, size: 30 * s, color: _Brand.ink),
                              ),
                              SizedBox(width: 20 * s),
                              Expanded(child: Text(b.trim(), style: font(f == PostFormat.wide ? 38 : 36, w: FontWeight.w600, h: 1.4), maxLines: 1, overflow: TextOverflow.ellipsis)),
                            ],
                          ),
                        ),
                    ],
                    const Spacer(),
                    if (c.source.trim().isNotEmpty)
                      Padding(
                        padding: EdgeInsets.only(bottom: 18 * s),
                        child: Text('${rtl ? 'المصدر' : 'Source'}: ${c.source.trim()}', style: font(26, color: sub, h: 1.4), maxLines: 1, overflow: TextOverflow.ellipsis),
                      ),
                    if (c.cta.trim().isNotEmpty)
                      Container(
                        padding: EdgeInsets.symmetric(horizontal: 40 * s, vertical: 20 * s),
                        decoration: BoxDecoration(color: _Brand.green, borderRadius: BorderRadius.circular(22 * s)),
                        child: Text(c.cta.trim(), style: font(36, w: FontWeight.w700, color: _Brand.ink, h: 1.3)),
                      ),
                    SizedBox(height: 36 * s),
                    Row(
                      children: [
                        Image.asset(dark ? 'assets/brand/zypro_wordmark_light.png' : 'assets/brand/zypro_wordmark.png', height: 66 * s),
                        const Spacer(),
                        Directionality(
                          textDirection: TextDirection.ltr,
                          child: Text(footerText, style: font(26, color: sub, h: 1.2)),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// علامة Zypro (سهمان) — من assets/brand/zypro_mark.svg
class _MarkPainter extends CustomPainter {
  _MarkPainter(this.color);
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final k = size.width / 100;
    canvas.save();
    canvas.translate(size.width / 2, size.height / 2);
    canvas.rotate(-2 * math.pi / 180);
    canvas.translate(-size.width / 2, -size.height / 2);
    final p = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 20 * k
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.miter;
    canvas.drawPath(Path()..moveTo(44 * k, 11 * k)..lineTo(84 * k, 11 * k)..lineTo(84 * k, 53 * k), p);
    canvas.drawPath(Path()..moveTo(11 * k, 40 * k)..lineTo(51 * k, 40 * k)..lineTo(51 * k, 83 * k), p);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_MarkPainter old) => old.color != color;
}
