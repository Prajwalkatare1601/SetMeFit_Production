import 'dart:math' as math;
import 'package:flutter/material.dart';

/// A reference-image based health wheel.
///
/// Add the target wheel artwork to:
///   assets/images/health_wheel.png
///
/// The artwork supplies the five photographic sectors and their labels.
/// This widget masks/rebuilds the center so the score and delta stay dynamic.
class WheelWithCenter extends StatefulWidget {
  final double diameter;
  final List<String> labels;
  final List<IconData> icons;
  final double visibleScore;
  final double delta;
  final double minScore;
  final double maxScore;
  final int selectedIndex;
  final ValueChanged<int> onSliceTap;

  const WheelWithCenter({
    super.key,
    required this.diameter,
    required this.labels,
    required this.icons,
    required this.visibleScore,
    this.delta = 0,
    this.minScore = 250,
    this.maxScore = 1000,
    this.selectedIndex = -1,
    required this.onSliceTap,
  });

  @override
  State<WheelWithCenter> createState() => _WheelWithCenterState();
}

class _WheelWithCenterState extends State<WheelWithCenter>
    with SingleTickerProviderStateMixin {
  static const Color _neonGreen = Color(0xFF5CFF36);
  static const String _artwork = 'assets/images/health_wheel.png';

  final GlobalKey _wheelKey = GlobalKey();
  late final AnimationController _scoreController;
  late Animation<double> _scoreAnimation;

  @override
  void initState() {
    super.initState();
    _scoreController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 850),
    );
    _scoreAnimation = Tween<double>(begin: 0, end: widget.visibleScore).animate(
      CurvedAnimation(parent: _scoreController, curve: Curves.easeOutCubic),
    );
    _scoreController.forward();
  }

  @override
  void didUpdateWidget(covariant WheelWithCenter oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.visibleScore != widget.visibleScore) {
      _scoreAnimation =
          Tween<double>(
            begin: _scoreAnimation.value,
            end: widget.visibleScore,
          ).animate(
            CurvedAnimation(
              parent: _scoreController,
              curve: Curves.easeOutCubic,
            ),
          );
      _scoreController
        ..reset()
        ..forward();
    }
  }

  @override
  void dispose() {
    _scoreController.dispose();
    super.dispose();
  }

  double _scorePercent(double score) {
    if (widget.maxScore <= widget.minScore) return 0;
    return (((score - widget.minScore) / (widget.maxScore - widget.minScore))
            .clamp(0.0, 1.0))
        .toDouble();
  }

  String _rating(double percent) {
    if (percent < 0.33) return 'Needs care';
    if (percent < 0.66) return 'Fair';
    return 'Good';
  }

  int _indexForSector(String sectorName) {
    final lower = sectorName.toLowerCase();
    return widget.labels.indexWhere((label) {
      final l = label.toLowerCase();
      if (lower == 'well-being') {
        return l.contains('well') && l.contains('being');
      }
      if (lower == 'activity') {
        return l.contains('activit');
      }
      return l.contains(lower);
    });
  }

  /// Hit testing uses the petal paths so taps follow each sector shape
  /// instead of a circular hit zone.
  int _hitTest(Offset local, Size size) {
    final x = local.dx / size.width;
    final y = local.dy / size.height;
    final centerDistance = math.sqrt(
      math.pow(x - 0.5, 2) + math.pow(y - 0.5, 2),
    );

    // Keep the center score badge from activating a petal.
    if (centerDistance < 0.205) return -1;

    const sectorNames = ['tongue', 'activity', 'medical', 'diet', 'well-being'];
    final painter = _PetalHighlightPainter(
      labels: widget.labels,
      selectedIndex: -1,
    );

    for (var sector = 0; sector < sectorNames.length; sector++) {
      final index = _indexForSector(sectorNames[sector]);
      if (index >= 0 && painter._sectorPath(size, sector).contains(local)) {
        return index;
      }
    }
    return -1;
  }

  void _handleTap(TapDownDetails details) {
    final box = _wheelKey.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final local = box.globalToLocal(details.globalPosition);
    final index = _hitTest(local, box.size);
    if (index >= 0 && index < widget.labels.length) {
      widget.onSliceTap(index);
    }
  }

  @override
  Widget build(BuildContext context) {
    final size = widget.diameter;
    final centerDiameter = size * 0.405;
    final percent = _scorePercent(widget.visibleScore);
    final scoreFont = (size * 0.105).clamp(25.0, 58.0).toDouble();
    final deltaFont = (size * 0.045).clamp(11.0, 21.0).toDouble();
    final labelFont = (size * 0.048).clamp(12.0, 25.0).toDouble();

    return SizedBox(
      width: size,
      height: size,
      child: GestureDetector(
        key: _wheelKey,
        behavior: HitTestBehavior.opaque,
        onTapDown: _handleTap,
        child: Stack(
          alignment: Alignment.center,
          children: [
            // Exact sector layout comes from the provided reference artwork.
            ClipOval(
              child: Image.asset(
                _artwork,
                width: size,
                height: size,
                fit: BoxFit.contain,
                errorBuilder: (context, error, stackTrace) {
                  return _missingArtwork(size);
                },
              ),
            ),

            // Selection accent on top of the selected sector.
            if (widget.selectedIndex >= 0)
              IgnorePointer(
                child: CustomPaint(
                  size: Size(size, size),
                  painter: _PetalHighlightPainter(
                    labels: widget.labels,
                    selectedIndex: widget.selectedIndex,
                  ),
                ),
              ),

            // Rebuild the middle badge dynamically, hiding the static score
            // printed in the reference image.
            Container(
              width: centerDiameter,
              height: centerDiameter,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                gradient: const RadialGradient(
                  colors: [
                    Color(0xFF073A2C),
                    Color(0xFF021D1B),
                    Color(0xFF010B13),
                  ],
                  stops: [0.0, 0.72, 1.0],
                ),
                border: Border.all(
                  color: _neonGreen.withOpacity(0.9),
                  width: size * 0.009,
                ),
                boxShadow: [
                  BoxShadow(
                    color: _neonGreen.withOpacity(0.75),
                    blurRadius: size * 0.045,
                    spreadRadius: size * 0.006,
                  ),
                  BoxShadow(
                    color: const Color(0xFF00E5FF).withOpacity(0.25),
                    blurRadius: size * 0.07,
                  ),
                ],
              ),
              child: AnimatedBuilder(
                animation: _scoreAnimation,
                builder: (context, _) {
                  final score = _scoreAnimation.value;
                  final scorePercent = _scorePercent(score);
                  final positive = widget.delta >= 0;
                  final deltaColor = positive
                      ? _neonGreen
                      : const Color(0xFFFF6868);

<<<<<<< HEAD
            // 4. Central Telemetry Content
            AnimatedBuilder(
              animation: _scoreAnim,
              builder: (context, _) {
                final displayScore = _scoreAnim.value.isNaN
                    ? 0
                    : _scoreAnim.value.round();
                final percent = _toPercent(displayScore.toDouble());

                return SizedBox(
                  width: innerR * 1.5,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (widget.delta != 0)
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
                          decoration: BoxDecoration(
                            color: (widget.delta >= 0
                                    ? const Color(0xFF10B981)
                                    : const Color(0xFFF43F5E))
                                .withOpacity(0.16),
                            borderRadius: BorderRadius.circular(10),
                            border: Border.all(
                              color: (widget.delta >= 0
                                      ? const Color(0xFF10B981)
                                      : const Color(0xFFF43F5E))
                                  .withOpacity(0.4),
                              width: 1,
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                widget.delta >= 0
                                    ? Icons.arrow_drop_up_rounded
                                    : Icons.arrow_drop_down_rounded,
                                size: 14,
                                color: widget.delta >= 0
                                    ? const Color(0xFF10B981)
                                    : const Color(0xFFF43F5E),
                              ),
                              Text(
                                '${widget.delta >= 0 ? '+' : ''}${widget.delta.toInt()}',
                                style: TextStyle(
                                  fontSize: 9.5,
                                  fontWeight: FontWeight.w800,
                                  color: widget.delta >= 0
                                      ? const Color(0xFF10B981)
                                      : const Color(0xFFF43F5E),
                                ),
                              ),
                            ],
                          ),
                        ),

                      const SizedBox(height: 3),

                      // Large Bold Score
                      Text(
                        displayScore <= 0 ? '---' : displayScore.toString(),
                        style: const TextStyle(
                          fontSize: 34,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                          letterSpacing: -1.0,
                          height: 1.05,
                        ),
=======
                  return Padding(
                    padding: EdgeInsets.symmetric(
                      horizontal: size * 0.018,
                      vertical: size * 0.012,
                    ),
                    child: FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            Icons.monitor_heart_outlined,
                            color: _neonGreen,
                            size: size * 0.075,
                          ),
                          SizedBox(height: size * 0.008),
                          Text(
                            'Health Score',
                            maxLines: 1,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white,
                              fontSize: labelFont * 0.83,
                              fontWeight: FontWeight.w800,
                              height: 1,
                            ),
                          ),
                          FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              score.toInt().toString(),
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: scoreFont,
                                fontWeight: FontWeight.w900,
                                height: 1.0,
                                shadows: const [
                                  Shadow(
                                    color: Colors.black54,
                                    blurRadius: 8,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          Container(
                            width: size * 0.20,
                            padding: EdgeInsets.symmetric(
                              vertical: size * 0.006,
                            ),
                            decoration: BoxDecoration(
                              color: _neonGreen,
                              borderRadius: BorderRadius.circular(size),
                              boxShadow: [
                                BoxShadow(
                                  color: _neonGreen.withOpacity(0.55),
                                  blurRadius: size * 0.025,
                                ),
                              ],
                            ),
                            child: Text(
                              _rating(scorePercent),
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                color: const Color(0xFF06341B),
                                fontSize: labelFont * 0.95,
                                fontWeight: FontWeight.w900,
                                height: 1.0,
                              ),
                            ),
                          ),
                          SizedBox(height: size * 0.012),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                positive
                                    ? Icons.arrow_upward_rounded
                                    : Icons.arrow_downward_rounded,
                                color: deltaColor,
                                size: deltaFont * 1.35,
                              ),
                              SizedBox(width: size * 0.008),
                              Text(
                                '${positive ? '+' : '-'}${widget.delta.abs().toInt()}',
                                style: TextStyle(
                                  color: Colors.white,
                                  fontSize: deltaFont,
                                  fontWeight: FontWeight.w900,
                                  height: 1,
                                ),
                              ),
                            ],
                          ),
                        ],
>>>>>>> e4a364c (Added background images in health wheel)
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _missingArtwork(double size) {
    return Container(
      width: size,
      height: size,
      color: const Color(0xFF061322),
      alignment: Alignment.center,
      padding: EdgeInsets.all(size * 0.08),
      child: Text(
        'Add the wheel artwork at\\n$_artwork',
        textAlign: TextAlign.center,
        style: TextStyle(
          color: Colors.white,
          fontSize: size * 0.035,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

/// Sector-shaped selection glow.
/// The paths follow the five petals in the reference artwork. The center badge
/// is painted above this layer, so the inner edges stay hidden beneath it.
class _PetalHighlightPainter extends CustomPainter {
  final List<String> labels;
  final int selectedIndex;

  const _PetalHighlightPainter({
    required this.labels,
    required this.selectedIndex,
  });

  int _indexFor(List<String> names) {
    return labels.indexWhere((label) {
      final value = label.toLowerCase();
      if (names.length == 2) {
        return value.contains(names[0]) && value.contains(names[1]);
      }
      return value.contains(names.first);
    });
  }

  Path _sectorPath(Size size, int sector) {
    final w = size.width;
    final h = size.height;
    final p = Path();

    // All coordinates are normalized to the reference image.
    switch (sector) {
      case 0: // Tongue — upper left
        p.moveTo(w * .50, h * .015);
        p.cubicTo(w * .39, h * .012, w * .27, h * .018, w * .20, h * .055);
        p.cubicTo(w * .12, h * .105, w * .09, h * .205, w * .105, h * .265);
        p.cubicTo(w * .13, h * .315, w * .245, h * .335, w * .325, h * .355);
        p.cubicTo(w * .395, h * .375, w * .435, h * .315, w * .50, h * .285);
        p.close();
        break;

      case 1: // Activity — upper right
        p.moveTo(w * .50, h * .015);
        p.cubicTo(w * .61, h * .012, w * .73, h * .018, w * .80, h * .055);
        p.cubicTo(w * .88, h * .105, w * .91, h * .205, w * .895, h * .265);
        p.cubicTo(w * .87, h * .315, w * .755, h * .335, w * .675, h * .355);
        p.cubicTo(w * .605, h * .375, w * .565, h * .315, w * .50, h * .285);
        p.close();
        break;

      case 2: // Medical — right
        p.moveTo(w * .895, h * .265);
        p.cubicTo(w * .94, h * .30, w * .965, h * .405, w * .955, h * .535);
        p.cubicTo(w * .95, h * .665, w * .90, h * .765, w * .835, h * .805);
        p.cubicTo(w * .775, h * .84, w * .715, h * .765, w * .675, h * .70);
        p.cubicTo(w * .635, h * .635, w * .635, h * .49, w * .675, h * .355);
        p.close();
        break;

      case 3: // Diet — bottom
        p.moveTo(w * .325, h * .70);
        p.cubicTo(w * .375, h * .765, w * .43, h * .825, w * .50, h * .89);
        p.cubicTo(w * .57, h * .825, w * .625, h * .765, w * .675, h * .70);
        p.cubicTo(w * .635, h * .635, w * .60, h * .49, w * .50, h * .405);
        p.cubicTo(w * .40, h * .49, w * .365, h * .635, w * .325, h * .70);
        p.close();
        break;

      default: // Well-being — left
        p.moveTo(w * .105, h * .265);
        p.cubicTo(w * .06, h * .30, w * .035, h * .405, w * .045, h * .535);
        p.cubicTo(w * .05, h * .665, w * .10, h * .765, w * .165, h * .805);
        p.cubicTo(w * .225, h * .84, w * .285, h * .765, w * .325, h * .70);
        p.cubicTo(w * .365, h * .635, w * .365, h * .49, w * .325, h * .355);
        p.close();
    }
    return p;
  }

  @override
  void paint(Canvas canvas, Size size) {
    const sectors = [
      ['tongue'],
      ['activit'],
      ['medical'],
      ['diet'],
      ['well', 'being'],
    ];

    for (var sector = 0; sector < sectors.length; sector++) {
      final index = _indexFor(sectors[sector]);
      if (index < 0 || index != selectedIndex) {
        continue;
      }

      final path = _sectorPath(size, sector);
      const glowColor = Color(0xFF5CFF36);

      // Soft colored wash is clipped to the actual petal, not a circle.
      canvas.save();
      canvas.clipPath(path);
      final wash = Paint()
        ..shader = RadialGradient(
          center: const Alignment(0, 0),
          radius: 1.1,
          colors: [
            glowColor.withOpacity(.12),
            glowColor.withOpacity(.025),
            Colors.transparent,
          ],
          stops: const [0, .58, 1],
        ).createShader(Offset.zero & size);
      canvas.drawRect(Offset.zero & size, wash);
      canvas.restore();
    }
  }

  @override
  bool shouldRepaint(covariant _PetalHighlightPainter oldDelegate) {
    return oldDelegate.selectedIndex != selectedIndex ||
        oldDelegate.labels != labels;
  }
}
