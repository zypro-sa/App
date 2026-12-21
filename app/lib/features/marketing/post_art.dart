import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';

import 'marketing_data.dart';
import 'post_icons.dart';
import '../../core/company_info.dart';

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

    TextStyle font(double size, {FontWeight w = FontWeight.w400, Color? color, double h = 1.45}) =>
        GoogleFonts.ibmPlexSansArabic(fontSize: size * s, fontWeight: w, color: color ?? fg, height: h, letterSpacing: 0);

    final tag = c.tag.trim().isNotEmpty ? c.tag.trim() : (post.kind == PostKind.update ? (rtl ? 'تحديث نظامي' : 'Regulatory update') : '');
    final bullets = c.bullets.where((b) => b.trim().isNotEmpty).take(f == PostFormat.wide ? 2 : 4).toList();
    final footerText = rtl ? '${CompanyInfo.website}  ·  ${CompanyInfo.phone}' : '${CompanyInfo.website}  ·  +966 ${CompanyInfo.phone}';
    final mainIcon = postIcon(c.icon.isNotEmpty ? c.icon : null, fallback: switch (post.kind) {
      PostKind.update => Icons.campaign_rounded,
      PostKind.tip => Icons.lightbulb_rounded,
      PostKind.general => Icons.star_rounded,
      PostKind.offer => Icons.verified_rounded,
    });
    final sideIcons = c.icons.where(postIcons.containsKey).take(3).map((k) => postIcons[k]!).toList();
    final wide = f == PostFormat.wide;
    final artD = switch (f) { PostFormat.square => 330.0, PostFormat.story => 560.0, PostFormat.wide => 360.0 };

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
              // نقاط زخرفية في الزاوية العليا
              PositionedDirectional(
                top: 0,
                end: 0,
                width: 300 * s,
                height: 300 * s,
                child: CustomPaint(painter: _DotsPainter(dark ? _Brand.green.withValues(alpha: .22) : _Brand.green.withValues(alpha: .35), 26 * s, 4 * s)),
              ),
              // الرسم: أيقونة رئيسية في دائرة متدرجة وحولها أيقونات صغيرة
              if (wide)
                PositionedDirectional(end: pad, top: (f.h - artD) / 2 - 20, width: artD, height: artD, child: _Illustration(main: mainIcon, side: sideIcons, dark: dark))
              else
                PositionedDirectional(
                  end: f == PostFormat.story ? (f.w - artD) / 2 : pad * .7,
                  bottom: f == PostFormat.story ? 330 * s : 205 * s,
                  width: artD,
                  height: artD,
                  child: _Illustration(main: mainIcon, side: sideIcons, dark: dark),
                ),
              Padding(
                padding: EdgeInsetsDirectional.fromSTEB(pad, pad, wide ? pad + artD + 40 : pad, pad),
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
                              Flexible(
                                child: ConstrainedBox(
                                  constraints: BoxConstraints(maxWidth: f == PostFormat.square ? f.w * .56 : double.infinity),
                                  child: Text(b.trim(), style: font(f == PostFormat.wide ? 38 : 36, w: FontWeight.w600, h: 1.4), maxLines: 1, overflow: TextOverflow.ellipsis),
                                ),
                              ),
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

class _Illustration extends StatelessWidget {
  const _Illustration({required this.main, required this.side, required this.dark});
  final IconData main;
  final List<IconData> side;
  final bool dark;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, box) {
      final d = box.maxWidth;
      final core = d * .6;
      final b = d * .22;
      // مواضع الأيقونات الصغيرة حول الدائرة (زوايا ثابتة متوازنة)
      const angles = [-2.35, -0.45, 1.75];
      return Stack(
        clipBehavior: Clip.none,
        children: [
          // هالة خارجية
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: _Brand.green.withValues(alpha: dark ? .10 : .12),
                border: Border.all(color: _Brand.green.withValues(alpha: dark ? .28 : .35), width: d * .006),
              ),
            ),
          ),
          // الدائرة الرئيسية
          Center(
            child: Container(
              width: core,
              height: core,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [Color(0xFF3BE0AE), _Brand.green, Color(0xFF0E9C72)]),
                boxShadow: [BoxShadow(color: _Brand.green.withValues(alpha: .35), blurRadius: d * .12, offset: Offset(0, d * .03))],
              ),
              child: Icon(main, size: core * .5, color: _Brand.ink),
            ),
          ),
          for (var i = 0; i < side.length; i++)
            Positioned(
              left: d / 2 + (d / 2 - b * .35) * math.cos(angles[i]) - b / 2,
              top: d / 2 + (d / 2 - b * .35) * math.sin(angles[i]) - b / 2,
              width: b,
              height: b,
              child: Container(
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: dark ? const Color(0xFF2A2A33) : Colors.white,
                  border: Border.all(color: _Brand.green.withValues(alpha: .5), width: d * .008),
                  boxShadow: [BoxShadow(color: Colors.black.withValues(alpha: dark ? .3 : .08), blurRadius: d * .05, offset: Offset(0, d * .015))],
                ),
                child: Icon(side[i], size: b * .5, color: dark ? _Brand.green : _Brand.greenText),
              ),
            ),
          // لمعات صغيرة
          Positioned(left: d * .08, top: d * .5, child: Icon(Icons.auto_awesome, size: d * .09, color: _Brand.green.withValues(alpha: .7))),
          Positioned(right: d * .02, bottom: d * .2, child: Container(width: d * .035, height: d * .035, decoration: BoxDecoration(color: _Brand.green.withValues(alpha: .6), shape: BoxShape.circle))),
        ],
      );
    });
  }
}

class _DotsPainter extends CustomPainter {
  _DotsPainter(this.color, this.gap, this.r);
  final Color color;
  final double gap;
  final double r;

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()..color = color;
    for (double y = gap; y < size.height; y += gap) {
      for (double x = gap; x < size.width; x += gap) {
        // تتلاشى النقاط باتجاه داخل الصورة
        final fade = ((x / size.width) + (1 - y / size.height)) / 2;
        canvas.drawCircle(Offset(x, y), r * (0.4 + fade * .6), p..color = color.withValues(alpha: color.a * fade));
      }
    }
  }

  @override
  bool shouldRepaint(_DotsPainter old) => old.color != color || old.gap != gap;
}
