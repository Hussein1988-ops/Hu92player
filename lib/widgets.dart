import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'engine.dart';
import 'theme.dart';

final _e = Hu92Engine.instance;

/// نص يتحرك تلقائياً (ذهاباً وإياباً) إذا كان أطول من المساحة المتاحة
class MarqueeText extends StatefulWidget {
  final String text;
  final TextStyle? style;
  final bool center;
  const MarqueeText(this.text, {super.key, this.style, this.center = false});

  @override
  State<MarqueeText> createState() => _MarqueeTextState();
}

class _MarqueeTextState extends State<MarqueeText> {
  final ScrollController _c = ScrollController();
  bool _alive = true;

  @override
  void initState() {
    super.initState();
    _loop();
  }

  @override
  void didUpdateWidget(MarqueeText old) {
    super.didUpdateWidget(old);
    if (old.text != widget.text && _c.hasClients) _c.jumpTo(0);
  }

  Future<void> _loop() async {
    while (_alive) {
      await Future.delayed(const Duration(milliseconds: 1800));
      if (!_alive || !_c.hasClients) continue;
      final max = _c.position.maxScrollExtent;
      if (max <= 1) continue;
      final ms = (max * 28).round().clamp(1200, 25000).toInt();
      try {
        await _c.animateTo(max,
            duration: Duration(milliseconds: ms), curve: Curves.linear);
        if (!_alive) break;
        await Future.delayed(const Duration(milliseconds: 1200));
        if (!_alive || !_c.hasClients) continue;
        await _c.animateTo(0,
            duration: Duration(milliseconds: ms), curve: Curves.linear);
      } catch (_) {}
    }
  }

  @override
  void dispose() {
    _alive = false;
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, cons) => SingleChildScrollView(
        controller: _c,
        scrollDirection: Axis.horizontal,
        physics: const NeverScrollableScrollPhysics(),
        child: ConstrainedBox(
          constraints: BoxConstraints(
              minWidth: cons.maxWidth.isFinite ? cons.maxWidth : 0),
          child: Text(
            widget.text,
            style: widget.style,
            maxLines: 1,
            softWrap: false,
            textAlign: widget.center ? TextAlign.center : null,
          ),
        ),
      ),
    );
  }
}

/// صورة الأغنية/الفيديو: صورة مخصصة ← غلاف مدمج ← تدرج لوني مع إيموجي
/// إذا لم تُحدد [size] تملأ المساحة المتاحة.
class CoverArt extends StatelessWidget {
  final Entry? entry;
  final double? size;
  final double radius;
  const CoverArt({super.key, required this.entry, this.size, this.radius = 14});

  @override
  Widget build(BuildContext context) {
    final en = entry;
    final g = gradFor(en?.title ?? 'hu92');
    final isV = en?.isVideo ?? false;
    final fallback = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: g,
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Center(
        child: Text(isV ? '🎬' : '🎵',
            style: TextStyle(fontSize: (size ?? 90) * 0.42)),
      ),
    );

    Widget inner = fallback;
    if (en != null) {
      inner = ValueListenableBuilder<int>(
        valueListenable: _e.coverVersion,
        builder: (_, __, ___) => FutureBuilder<ImageProvider?>(
          future: _e.coverFor(en),
          builder: (_, snap) {
            final img = snap.data;
            return AnimatedSwitcher(
              duration: const Duration(milliseconds: 350),
              child: img == null
                  ? SizedBox.expand(key: const ValueKey('fallback'), child: fallback)
                  : SizedBox.expand(
                      key: ValueKey(img),
                      child: Image(
                        image: ResizeImage.resizeIfNeeded(
                            ((size ?? 140) * 3).round(), null, img),
                        fit: BoxFit.cover,
                        gaplessPlayback: true,
                      ),
                    ),
            );
          },
        ),
      );
    }

    final box = ClipRRect(borderRadius: BorderRadius.circular(radius), child: inner);
    return size == null ? box : SizedBox(width: size, height: size, child: box);
  }
}

/// أعمدة المعادل المتحركة (تظهر بجانب الأغنية الحالية)
class EqBars extends StatefulWidget {
  final Color color;
  final double height;
  final bool active;
  const EqBars({super.key, required this.color, this.height = 18, this.active = true});

  @override
  State<EqBars> createState() => _EqBarsState();
}

class _EqBarsState extends State<EqBars> with SingleTickerProviderStateMixin {
  late final AnimationController _c =
      AnimationController(vsync: this, duration: const Duration(milliseconds: 1100));

  @override
  void initState() {
    super.initState();
    if (widget.active) _c.repeat();
  }

  @override
  void didUpdateWidget(EqBars old) {
    super.didUpdateWidget(old);
    if (widget.active && !_c.isAnimating) {
      _c.repeat();
    } else if (!widget.active && _c.isAnimating) {
      _c.stop();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 20,
      height: widget.height,
      child: AnimatedBuilder(
        animation: _c,
        builder: (_, __) => Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            for (var i = 0; i < 4; i++)
              Container(
                width: 3,
                height: widget.height *
                    (0.25 +
                        0.75 *
                            (0.5 +
                                0.5 * math.sin((_c.value + i * 0.21) * 2 * math.pi))),
                decoration: BoxDecoration(
                  color: widget.color,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// ظهور تدريجي مع انزلاق خفيف (للقوائم عند التصفح)
class FadeSlideIn extends StatelessWidget {
  final int index;
  final Widget child;
  const FadeSlideIn({super.key, required this.index, required this.child});

  @override
  Widget build(BuildContext context) {
    final delay = (index % 8) * 35;
    return TweenAnimationBuilder<double>(
      tween: Tween<double>(begin: 0, end: 1),
      duration: Duration(milliseconds: 260 + delay),
      curve: Curves.easeOutCubic,
      builder: (_, v, c) => Opacity(
        opacity: v,
        child: Transform.translate(offset: Offset(0, 18 * (1 - v)), child: c),
      ),
      child: child,
    );
  }
}

/// زر القلب (المفضلة) مع حركة عند التبديل
class FavButton extends StatelessWidget {
  final Entry entry;
  final double size;
  const FavButton({super.key, required this.entry, this.size = 26});

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<Entry>>(
      valueListenable: _e.favorites,
      builder: (_, __, ___) {
        final f = _e.isFav(entry.path);
        return IconButton(
          iconSize: size,
          onPressed: () => _e.toggleFav(entry),
          icon: AnimatedSwitcher(
            duration: const Duration(milliseconds: 250),
            transitionBuilder: (c, a) => ScaleTransition(scale: a, child: c),
            child: Icon(
              f ? Icons.favorite_rounded : Icons.favorite_border_rounded,
              key: ValueKey(f),
              color: f ? const Color(0xFFFF4D79) : Colors.white70,
            ),
          ),
        );
      },
    );
  }
}
