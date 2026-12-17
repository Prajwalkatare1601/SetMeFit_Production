import 'dart:math' as math;
import 'package:flutter/material.dart';

/// A reference-image based health wheel.
///
/// Add the target wheel artwork to:
///   assets/images/health_wheel.png
///
/// The artwork supplies the five photographic sectors and their labels.
/// This widget masks/rebuilds the center so the score and delta stay dynamic.
import 'package:flutter/services.dart';

/// A futuristic, cyber-aesthetic donut chart that displays 5 interactive health pillars:
/// Activities, Well-being, Diet, Medical, and Tongue.
///
/// Features:
/// - Replaces the legacy speedometer with a clean, high-tech glowing central core.
/// - Dynamic interactive tap animation with spring bounce and radial slice pop.
/// - Vibrant neon cyber-glass aesthetic matching the dark futuristic theme.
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
    required this.delta,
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
    with TickerProviderStateMixin {
  final GlobalKey _key = GlobalKey();
  final double gapDegrees = 2.4;

  // Animation controllers
  late final AnimationController _scoreCtrl;
  late final AnimationController _pulseCtrl;
  late final AnimationController _tapCtrl;

  late Animation<double> _scoreAnim;
  late Animation<double> _tapScaleAnim;
  late Animation<double> _tapPopAnim;

  int _selectedSlice = -1;
  int _animatingSlice = -1;

  // Futuristic Neon Pillar Colors
  static const List<Color> _sliceColors = [
    Color(0xFF6366F1), // Activities - Cyber Indigo
    Color(0xFF8B5CF6), // Well-being - Cosmic Violet
    Color(0xFF0EA5E9), // Diet - Electric Sky
    Color(0xFFEC4899), // Medical - Neon Rose
    Color(0xFF84CC16), // Tongue - Bio Lime
  ];

  static const List<List<Color>> _sliceGradients = [
    [Color(0xFF6366F1), Color(0xFF4338CA)], // Activities
    [Color(0xFF8B5CF6), Color(0xFF6D28D9)], // Well-being
    [Color(0xFF0EA5E9), Color(0xFF0369A1)], // Diet
    [Color(0xFFEC4899), Color(0xFFBE185D)], // Medical
    [Color(0xFF84CC16), Color(0xFF4D7C0F)], // Tongue
  ];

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
    _selectedSlice = widget.selectedIndex >= 0 ? widget.selectedIndex : 0;

    final targetScore = (widget.visibleScore.isNaN || widget.visibleScore < 0)
        ? 0.0
        : widget.visibleScore;

    // Score count-up animation
    _scoreCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1000),
    );
    _scoreAnim = Tween<double>(begin: 0.0, end: targetScore).animate(
      CurvedAnimation(parent: _scoreCtrl, curve: Curves.easeOutCubic),
    );
    _scoreCtrl.forward();

    // Subtle ambient breathing glow animation
    _pulseCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2400),
    )..repeat(reverse: true);

    // Tap feedback spring animation
    _tapCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 320),
    );

    // Internal curved intervals ensure bounds stay strictly within 0.0 .. 1.0
    _tapScaleAnim = TweenSequence<double>([
      TweenSequenceItem(
        tween: Tween(begin: 1.0, end: 0.88).chain(CurveTween(curve: Curves.easeInOut)),
        weight: 35,
      ),
      TweenSequenceItem(
        tween: Tween(begin: 0.88, end: 1.12).chain(CurveTween(curve: Curves.easeOut)),
        weight: 35,
      ),
      TweenSequenceItem(
        tween: Tween(begin: 1.12, end: 1.0).chain(CurveTween(curve: Curves.easeInOut)),
        weight: 30,
      ),
    ]).animate(_tapCtrl);

    _tapPopAnim = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _tapCtrl, curve: Curves.easeOut),
    );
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
      final safeOld = _scoreAnim.value.isNaN ? 0.0 : _scoreAnim.value;
      final safeNew = (widget.visibleScore.isNaN || widget.visibleScore < 0)
          ? 0.0
          : widget.visibleScore;
      _scoreAnim = Tween<double>(
        begin: safeOld,
        end: safeNew,
      ).animate(CurvedAnimation(parent: _scoreCtrl, curve: Curves.easeOutCubic));
      _scoreCtrl
        ..reset()
        ..forward();
    }
    if (widget.selectedIndex != oldWidget.selectedIndex &&
        widget.selectedIndex >= 0) {
      setState(() {
        _selectedSlice = widget.selectedIndex;
      });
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
    _scoreCtrl.dispose();
    _pulseCtrl.dispose();
    _tapCtrl.dispose();
    super.dispose();
  }

  double _toPercent(double value) {
    if (value.isNaN) return 0.0;
    final min = widget.minScore;
    final max = widget.maxScore;
    if (max <= min) return 0.0;
    return ((value - min) / (max - min)).clamp(0.0, 1.0);
  }

  String _ratingText(double p) {
    if (p < 0.35) return 'Needs Focus';
    if (p < 0.65) return 'Good Pace';
    if (p < 0.85) return 'Optimal';
    return 'Peak Form';
  }

  Color _activeColor() {
    if (_selectedSlice >= 0 && _selectedSlice < _sliceColors.length) {
      return _sliceColors[_selectedSlice];
    }
    return const Color(0xFF00E5FF);
  }

  void _handleSliceTap(int slice) {
    if (slice < 0 || slice >= widget.labels.length) return;

    HapticFeedback.mediumImpact();
    setState(() {
      _selectedSlice = slice;
      _animatingSlice = slice;
    });

    _tapCtrl.forward(from: 0.0);

    // Provide a 220ms delay so the user experiences the spring bounce and neon expansion
    Future.delayed(const Duration(milliseconds: 220), () {
      if (mounted) {
        widget.onSliceTap(slice);
      }
    });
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
    final outerR = size / 2;
    final innerR = outerR * 0.54;
    final sliceCount = widget.labels.length;
    final activeCol = _activeColor();

    return GestureDetector(
      key: _key,
      behavior: HitTestBehavior.opaque,
      onTapDown: _onTapDown,
      child: SizedBox(
        width: size,
        height: size,
        child: Stack(
          alignment: Alignment.center,
          children: [
            // 1. Futuristic Donut Slices & HUD Orbit
            AnimatedBuilder(
              animation: Listenable.merge([_tapPopAnim, _pulseCtrl]),
              builder: (context, _) {
                return CustomPaint(
                  size: Size(size, size),
                  painter: _FuturisticWheelPainter(
                    sliceCount: sliceCount,
                    gapDeg: gapDegrees,
                    innerRadius: innerR,
                    selectedIndex: _selectedSlice,
                    animatingIndex: _animatingSlice,
                    popProgress: _tapPopAnim.value,
                    pulseProgress: _pulseCtrl.value,
                    sliceGradients: _sliceGradients,
                    sliceColors: _sliceColors,
                  ),
                );
              },
            ),

            // 2. Interactive Pillar Buttons (Positioned is direct child of Stack!)
            ...List.generate(sliceCount, (i) {
              final sweep = 2 * pi / sliceCount;
              final start = -pi / 2 + sweep * i;
              final bis = start + sweep / 2;
              final placeR = innerR + (outerR - innerR) * 0.52;

              final isSelected = i == _selectedSlice;
              final isTapped = i == _animatingSlice;

              final cx = size / 2 + cos(bis) * placeR;
              final cy = size / 2 + sin(bis) * placeR;

              return Positioned(
                left: cx - 36,
                top: cy - 28,
                width: 72,
                child: AnimatedBuilder(
                  animation: _tapCtrl,
                  builder: (context, child) {
                    final pop = isSelected
                        ? (7.0 + (_tapPopAnim.value * 3.0))
                        : 0.0;
                    final dx = cos(bis) * pop;
                    final dy = sin(bis) * pop;
                    final scale = isTapped
                        ? _tapScaleAnim.value
                        : (isSelected ? 1.05 : 0.95);

                    return Transform.translate(
                      offset: Offset(dx, dy),
                      child: Transform.scale(
                        scale: scale,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // Sleek Icon Pod with Glow
                            Container(
                              width: isSelected ? 32 : 26,
                              height: isSelected ? 32 : 26,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                gradient: isSelected
                                    ? const LinearGradient(
                                        begin: Alignment.topLeft,
                                        end: Alignment.bottomRight,
                                        colors: [Colors.white, Color(0xFFF1F5F9)],
                                      )
                                    : LinearGradient(
                                        colors: [
                                          Colors.white.withOpacity(0.12),
                                          Colors.white.withOpacity(0.04),
                                        ],
                                      ),
                                border: Border.all(
                                  color: isSelected
                                      ? Colors.white
                                      : Colors.white.withOpacity(0.18),
                                  width: isSelected ? 2.0 : 1.0,
                                ),
                                boxShadow: isSelected
                                    ? [
                                        BoxShadow(
                                          color: _sliceColors[i].withOpacity(0.7),
                                          blurRadius: 12,
                                          spreadRadius: 1,
                                        ),
                                      ]
                                    : null,
                              ),
                              child: Center(
                                child: Icon(
                                  widget.icons[i],
                                  size: isSelected ? 16 : 13,
                                  color: isSelected
                                      ? _sliceColors[i]
                                      : Colors.white70,
                                ),
                              ),
                            ),
                            const SizedBox(height: 3),
                            // Pillar Category Title
                            Text(
                              widget.labels[i],
                              textAlign: TextAlign.center,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: isSelected ? Colors.white : Colors.white60,
                                fontWeight: isSelected
                                    ? FontWeight.w900
                                    : FontWeight.w600,
                                fontSize: isSelected ? 9.5 : 8.5,
                                letterSpacing: 0.3,
                                shadows: isSelected
                                    ? [
                                        Shadow(
                                          color: _sliceColors[i].withOpacity(0.9),
                                          blurRadius: 8,
                                        ),
                                      ]
                                    : null,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
              );
            }),

            // 3. Futuristic Central Core (Clean, Simple, Sci-Fi HUD)
            AnimatedBuilder(
              animation: _pulseCtrl,
              builder: (context, _) {
                final pulse = _pulseCtrl.value;
                return Container(
                  width: innerR * 1.82,
                  height: innerR * 1.82,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    gradient: const LinearGradient(
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                      colors: [
                        Color(0xFF131826),
                        Color(0xFF090B12),
                      ],
                    ),
                    border: Border.all(
                      color: activeCol.withOpacity(0.40 + (pulse * 0.20)),
                      width: 1.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: activeCol.withOpacity(0.25 + (pulse * 0.15)),
                        blurRadius: 20 + (pulse * 8),
                        spreadRadius: 1,
                      ),
                      BoxShadow(
                        color: Colors.black.withOpacity(0.7),
                        blurRadius: 16,
                        offset: const Offset(0, 4),
                      ),
                    ],
                  ),
                );
              },
            ),

            // 4. Central Telemetry Content
            AnimatedBuilder(
              animation: _scoreAnim,
              builder: (context, _) {
                final displayScore = _scoreAnim.value.isNaN
                    ? 0
                    : _scoreAnim.value.toInt();
                final percent = _toPercent(displayScore.toDouble());

                return SizedBox(
                  width: innerR * 1.5,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      // Delta Badge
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
                        displayScore.toString(),
                        style: const TextStyle(
                          fontSize: 34,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                          letterSpacing: -1.0,
                          height: 1.05,
                        ),
                      ),

                      const SizedBox(height: 1),

                      // Futuristic Label
                      Text(
                        'HEALTH SCORE',
                        style: TextStyle(
                          fontSize: 8.5,
                          fontWeight: FontWeight.w800,
                          color: Colors.white.withOpacity(0.5),
                          letterSpacing: 1.5,
                        ),
                      ),

                      const SizedBox(height: 2),

                      // Status Text
                      Text(
                        _ratingText(percent).toUpperCase(),
                        style: TextStyle(
                          fontSize: 9.5,
                          fontWeight: FontWeight.w900,
                          color: activeCol,
                          letterSpacing: 1.0,
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  void _onTapDown(TapDownDetails details) {
    final box = _key.currentContext?.findRenderObject() as RenderBox?;
    if (box == null) return;
    final local = box.globalToLocal(details.globalPosition);
    final center = Offset(box.size.width / 2, box.size.height / 2);
    final dx = local.dx - center.dx;
    final dy = local.dy - center.dy;
    final dist = sqrt(dx * dx + dy * dy);
    final outerR = box.size.width / 2;
    final innerR = outerR * 0.54;

    // Reject taps inside the center core or outside the donut ring
    if (dist < innerR || dist > outerR + 14) return;

    double angle = atan2(dy, dx);
    double angleFromTop = angle - (-pi / 2);
    angleFromTop %= (2 * pi);
    if (angleFromTop < 0) angleFromTop += 2 * pi;

    final slice = (angleFromTop / (2 * pi) * widget.labels.length).floor();
    if (slice >= 0 && slice < widget.labels.length) {
      _handleSliceTap(slice);
    }
  }
}

/// Custom painter that renders futuristic segmented donut arcs with radial pop and cyber HUD details.
class _FuturisticWheelPainter extends CustomPainter {
  final int sliceCount;
  final double gapDeg;
  final double innerRadius;
  final int selectedIndex;
  final int animatingIndex;
  final double popProgress;
  final double pulseProgress;
  final List<List<Color>> sliceGradients;
  final List<Color> sliceColors;

  _FuturisticWheelPainter({
    required this.sliceCount,
    required this.gapDeg,
    required this.innerRadius,
    required this.selectedIndex,
    required this.animatingIndex,
    required this.popProgress,
    required this.pulseProgress,
    required this.sliceGradients,
    required this.sliceColors,
  });

  @override
  void paint(Canvas canvas, Size size) {
    if (size.width <= 0 || size.height <= 0 || innerRadius <= 0) return;

    final cx = size.width / 2;
    final cy = size.height / 2;
    final center = Offset(cx, cy);
    final outerR = size.width / 2;
    final sweep = 2 * pi / sliceCount;
    final gap = gapDeg * pi / 180;

    // 1. Draw Outer Cyber Orbit HUD Ring
    final orbitPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..color = Colors.white.withOpacity(0.08);
    canvas.drawCircle(center, outerR + 2, orbitPaint);

    // 2. Draw Subtle Outer HUD Tick Marks
    final tickPaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.0
      ..color = Colors.white.withOpacity(0.14);
    for (int t = 0; t < 20; t++) {
      final a = t * (2 * pi / 20);
      final p1 = Offset(cx + cos(a) * (outerR + 2), cy + sin(a) * (outerR + 2));
      final p2 = Offset(cx + cos(a) * (outerR + 6), cy + sin(a) * (outerR + 6));
      canvas.drawLine(p1, p2, tickPaint);
    }

    // 3. Draw Donut Segments
    for (int i = 0; i < sliceCount; i++) {
      final start = -pi / 2 + i * sweep + gap / 2;
      final effSweep = sweep - gap;
      final bis = start + effSweep / 2;
      final isSelected = i == selectedIndex;
      final isAnimating = i == animatingIndex;

      canvas.save();

      // Radial pop for the selected / active slice
      final pop = isSelected
          ? (7.0 + (isAnimating ? popProgress * 3.0 : 0.0))
          : 0.0;
      if (pop > 0) {
        canvas.translate(cos(bis) * pop, sin(bis) * pop);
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
      final rect = Rect.fromCircle(center: center, radius: outerR);
      final innerRect = Rect.fromCircle(center: center, radius: innerRadius);

      final path = Path()
        ..addArc(rect, start, effSweep)
        ..arcTo(innerRect, start + effSweep, -effSweep, false)
        ..close();

      // Gradient Fill
      final gradients = sliceGradients[i % sliceGradients.length];
      final shader = SweepGradient(
        startAngle: start,
        endAngle: start + effSweep,
        colors: isSelected
            ? gradients
            : [
                gradients[0].withOpacity(0.70),
                gradients[1].withOpacity(0.70),
              ],
      ).createShader(rect);

      final fillPaint = Paint()..shader = shader;
      canvas.drawPath(path, fillPaint);

      // Selected Slice Outer Glow & Luminescent Border
      if (isSelected) {
        final strokePaint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0
          ..color = Colors.white.withOpacity(0.92);
        canvas.drawPath(path, strokePaint);

        // Hardware-accelerated glow stroke without complex mask filters
        final glowPaint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 4.0
          ..color = sliceColors[i % sliceColors.length].withOpacity(0.45);
        canvas.drawPath(path, glowPaint);
      } else {
        final borderPaint = Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.0
          ..color = Colors.white.withOpacity(0.12);
        canvas.drawPath(path, borderPaint);
      }

      canvas.restore();
    }

    // 4. Draw Inner Cyber Ring
    final activeCol = selectedIndex >= 0 && selectedIndex < sliceColors.length
        ? sliceColors[selectedIndex]
        : const Color(0xFF00E5FF);

    final innerRim = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5
      ..color = activeCol.withOpacity(0.35);
    canvas.drawCircle(center, innerRadius, innerRim);
  }

  @override
  bool shouldRepaint(covariant _FuturisticWheelPainter old) {
    return old.selectedIndex != selectedIndex ||
        old.animatingIndex != animatingIndex ||
        old.popProgress != popProgress ||
        old.pulseProgress != pulseProgress;
  }
}
