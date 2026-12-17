import 'package:flutter/material.dart';
import 'dart:ui';
import 'dart:math' as math;
import 'package:google_fonts/google_fonts.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'fitness_goal_screen.dart';

class BodyResultsScreen extends StatefulWidget {
  const BodyResultsScreen({super.key});

  @override
  State<BodyResultsScreen> createState() => _BodyResultsScreenState();
}

class _BodyResultsScreenState extends State<BodyResultsScreen>
    with TickerProviderStateMixin {
  // Logic variables
  Map<String, dynamic> _results = {};
  bool _showResults = false;
  bool _isLoading = true;

  // Storing fetched values for navigation to questionnaire
  double? _fetchedWeight;
  double? _fetchedHeight;
  double? _fetchedAge;
  String _fetchedGender = 'Male';

  late List<AnimationController> _controllers;
  late List<Animation<double>> _animations;

  // Intro screen control
  bool _showIntro = true;
  late AnimationController _introController;
  late Animation<double> _fadeAnimation;
  late Animation<double> _scaleAnimation;
  late Animation<double> _glowAnimation;

  @override
  void initState() {
    super.initState();

    // Intro animation setup
    _introController = AnimationController(
      duration: const Duration(milliseconds: 1000),
      vsync: this,
    );

    _fadeAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _introController, curve: const Interval(0.0, 0.4, curve: Curves.easeOut)),
    );

    _scaleAnimation = Tween<double>(begin: 0.7, end: 1.0).animate(
      CurvedAnimation(parent: _introController, curve: const Interval(0.0, 0.6, curve: Curves.elasticOut)),
    );

    _glowAnimation = Tween<double>(begin: 0.0, end: 1.0).animate(
      CurvedAnimation(parent: _introController, curve: const Interval(0.3, 1.0, curve: Curves.easeInOut)),
    );

    _introController.forward();

    // Auto-hide intro and start fetching
    Future.delayed(const Duration(milliseconds: 5000), () {
      if (mounted) {
        setState(() {
          _showIntro = false;
        });
      }
    });

    _controllers = [];
    _animations = [];

    // Trigger automatic data fetch
    _fetchProfileAndCalculate();
  }

  @override
  void dispose() {
    _introController.dispose();
    for (var controller in _controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  Future<void> _fetchProfileAndCalculate() async {
    final user = Supabase.instance.client.auth.currentUser;
    if (user == null) {
      _fetchedWeight = 68.0;
      _fetchedHeight = 172.0;
      _fetchedAge = 25.0;
      _fetchedGender = 'Male';
      _calculate(_fetchedWeight!, _fetchedHeight!, _fetchedAge!, _fetchedGender);
      if (mounted) setState(() => _isLoading = false);
      return;
    }

    try {
      // 1. Fetch from profiles using maybeSingle() to avoid PGRST116 when 0 rows exist
      final data = await Supabase.instance.client
          .schema('setmefit')
          .from('profiles')
          .select('weight, height, age, gender')
          .eq('id', user.id)
          .maybeSingle();

      double? weight = (data?['weight'] as num?)?.toDouble();
      double? height = (data?['height'] as num?)?.toDouble();
      double? age = (data?['age'] as num?)?.toDouble();
      String gender = data?['gender']?.toString() ?? '';

      // 2. If weight, height or age missing, check user_details table as fallback
      if (weight == null || weight <= 0 || height == null || height <= 0 || age == null || age <= 0) {
        final userDetails = await Supabase.instance.client
            .schema('setmefit')
            .from('user_details')
            .select('weight_kg, height_cm, dob, gender')
            .eq('id', user.id)
            .maybeSingle();

        if (userDetails != null) {
          if (weight == null || weight <= 0) {
            weight = (userDetails['weight_kg'] as num?)?.toDouble();
          }
          if (height == null || height <= 0) {
            height = (userDetails['height_cm'] as num?)?.toDouble();
          }
          if (gender.isEmpty && userDetails['gender'] != null) {
            gender = userDetails['gender'].toString();
          }
          if ((age == null || age <= 0) && userDetails['dob'] != null) {
            final dob = DateTime.tryParse(userDetails['dob'].toString());
            if (dob != null) {
              age = (DateTime.now().difference(dob).inDays / 365.25);
            }
          }
        }
      }

      // 3. Fallback defaults if still zero or null so calculation never divides by zero
      _fetchedWeight = (weight != null && weight > 0) ? weight : 68.0;
      _fetchedHeight = (height != null && height > 0) ? height : 172.0;
      _fetchedAge = (age != null && age > 0) ? age : 25.0;
      _fetchedGender = (gender.isNotEmpty && (gender == 'Male' || gender == 'Female')) ? gender : 'Male';

      // 4. If profiles row did not exist, auto-create/upsert so future reads find it immediately
      if (data == null) {
        try {
          await Supabase.instance.client.schema('setmefit').from('profiles').upsert({
            'id': user.id,
            'weight': _fetchedWeight,
            'height': _fetchedHeight,
            'age': _fetchedAge,
            'gender': _fetchedGender,
            'updated_at': DateTime.now().toIso8601String(),
          });
        } catch (_) {}
      }

      _calculate(_fetchedWeight!, _fetchedHeight!, _fetchedAge!, _fetchedGender);
    } catch (e) {
      debugPrint("Fetch Error: $e");
      // Fallback calculation so screen is never blank or throwing error banner
      _fetchedWeight = 68.0;
      _fetchedHeight = 172.0;
      _fetchedAge = 25.0;
      _fetchedGender = 'Male';
      _calculate(_fetchedWeight!, _fetchedHeight!, _fetchedAge!, _fetchedGender);
    } finally {
      if (mounted) setState(() => _isLoading = false);
    }
  }

  void _calculate(double weight, double height, double age, String gender) {
    final int genderValue = gender == 'Male' ? 1 : 0;
    final double safeWeight = weight > 0 ? weight : 68.0;
    final double safeHeight = height > 0 ? height : 172.0;
    final double safeAge = age > 0 ? age : 25.0;

    // Logic kept identical to your provided code
    double bmi = safeWeight / math.pow(safeHeight / 100, 2);
    double bmiSq = bmi * bmi;
    double bodyFat = -44.988 + (0.503 * safeAge) + (10.689 * genderValue) + (3.172 * bmi) - (0.026 * bmiSq) + (0.181 * bmi * genderValue) - (0.02 * bmi * safeAge) - (0.005 * bmiSq * genderValue) + (0.00021 * bmiSq * safeAge);
    bodyFat = bodyFat.clamp(3, 50);

    double leanMass = genderValue == 1
        ? (0.407 * safeWeight) + (0.267 * safeHeight) - 19.2
        : (0.252 * safeWeight) + (0.473 * safeHeight) - 48.3;

    double asm = (0.244 * safeWeight) + (7.8 * (safeHeight / 100)) - (0.098 * safeAge) + (6.6 * genderValue) - 3.3;
    double muscleMass = asm / 0.75;

    double tbw = genderValue == 1
        ? 2.447 - (0.09156 * safeAge) + (0.1074 * safeHeight) + (0.3362 * safeWeight)
        : -2.097 + (0.1069 * safeHeight) + (0.2466 * safeWeight);
    double bodyMoisture = (tbw / safeWeight) * 100;

    double boneMass = leanMass * 0.07;
    double protein = leanMass - tbw - boneMass;
    if (protein < 0) protein = leanMass * 0.17;

    double bmr = (10 * weight) + (6.25 * height) - (5 * age) + (genderValue == 1 ? 5 : -161);

    double visceralThreshold = (bmi * 0.35) + (age * 0.05) - (genderValue == 1 ? 5 : 8);
    String visceralFat = visceralThreshold < 10 ? 'Normal' : visceralThreshold < 15 ? 'High' : 'Very High';

    double subFat = bodyFat * 0.88;
    String obesityLevel = bmi < 18.5 ? 'Underweight' : bmi < 25 ? 'Normal' : bmi < 30 ? 'Overweight' : 'Obese';

    double athleteThreshold = genderValue == 1 ? 13 : 20;
    double fitThreshold = genderValue == 1 ? 17 : 24;
    double averageThreshold = genderValue == 1 ? 24 : 31;
    String bodyType = bodyFat <= athleteThreshold ? 'Athlete' : bodyFat <= fitThreshold ? 'Fit' : bodyFat <= averageThreshold ? 'Average' : 'Obese';

    double heightInches = height / 2.54;
    double inchOverFiveFeet = math.max(0, heightInches - 60);
    double standardWeight = genderValue == 1 ? 52 + (1.9 * inchOverFiveFeet) : 49 + (1.7 * inchOverFiveFeet);

    setState(() {
      _results = {
        'BMI': bmi.toStringAsFixed(1),
        'Body Fat Rate (%)': bodyFat.toStringAsFixed(2),
        'Muscle Mass (kg)': muscleMass.toStringAsFixed(2),
        'Body Moisture Rate (%)': bodyMoisture.toStringAsFixed(2),
        'Visceral Fat': visceralFat,
        'Bone Mass (kg)': boneMass.toStringAsFixed(2),
        'BMR (kcal/day)': bmr.toStringAsFixed(0),
        'Protein (kg)': protein.toStringAsFixed(2),
        'Obesity Levels': obesityLevel,
        'Subcutaneous Fat %': subFat.toStringAsFixed(2),
        'Lean Mass (kg)': leanMass.toStringAsFixed(2),
        'Body Type': bodyType,
        'Standard Weight (kg)': standardWeight.toStringAsFixed(2),
      };
      _showResults = true;
    });

    _controllers.clear();
    _animations.clear();
    for (int i = 0; i < _results.length; i++) {
      final controller = AnimationController(duration: const Duration(milliseconds: 800), vsync: this);
      final animation = Tween<double>(begin: 0.0, end: 1.0).animate(CurvedAnimation(parent: controller, curve: Curves.easeOutExpo));
      _controllers.add(controller);
      _animations.add(animation);
      Future.delayed(Duration(milliseconds: i * 150), () {
        if (mounted) controller.forward();
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final screenWidth = MediaQuery.sizeOf(context).width;

    return Scaffold(
      backgroundColor: Colors.black,
      body: Stack(
        children: [
          if (!_showIntro)
            Container(
              width: double.infinity,
              height: double.infinity,
              decoration: BoxDecoration(
                gradient: RadialGradient(center: Alignment.center, radius: 1.5, colors: [Colors.grey.shade900, Colors.black]),
              ),
              child: SafeArea(
                bottom: false,
                child: _isLoading
                    ? const Center(child: CircularProgressIndicator(color: Colors.orange))
                    : Stack(
                        children: [
                          Positioned.fill(
                            child: SingleChildScrollView(
                              padding: const EdgeInsets.only(bottom: 96),
                              child: Column(
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(20, 24, 20, 12),
                                    child: Text(
                                      "Zain from SetMeFit",
                                      textAlign: TextAlign.center,
                                      style: GoogleFonts.zenDots(
                                        fontSize: (screenWidth * 0.07).clamp(22.0, 28.0),
                                        fontWeight: FontWeight.bold,
                                        color: Colors.orange.shade500,
                                        shadows: [
                                          BoxShadow(color: Colors.orange.shade800, blurRadius: 20, spreadRadius: 2),
                                        ],
                                      ),
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
                                    child: Text(
                                      "Bio-Metric Scan Complete. Reviewing your stats:",
                                      textAlign: TextAlign.center,
                                      style: GoogleFonts.zenDots(
                                        fontSize: (screenWidth * 0.044).clamp(14.0, 18.0),
                                        fontStyle: FontStyle.italic,
                                        color: Colors.orange,
                                      ),
                                    ),
                                  ),
                                  if (_showResults) ...[
                                    Padding(
                                      padding: const EdgeInsets.fromLTRB(16, 18, 16, 20),
                                      child: Text(
                                        'YOUR BODY INSIGHTS',
                                        textAlign: TextAlign.center,
                                        style: GoogleFonts.zenDots(
                                          fontSize: (screenWidth * 0.058).clamp(18.0, 24.0),
                                          color: Colors.orange,
                                          fontWeight: FontWeight.bold,
                                          shadows: [const BoxShadow(color: Colors.yellow, blurRadius: 15)],
                                        ),
                                      ),
                                    ),
                                    Padding(
                                      padding: const EdgeInsets.symmetric(horizontal: 16.0),
                                      child: ListView.builder(
                                        shrinkWrap: true,
                                        physics: const NeverScrollableScrollPhysics(),
                                        itemCount: _results.length,
                                        itemBuilder: (context, index) {
                                          final key = _results.keys.elementAt(index);
                                          final value = _results[key];
                                          if (index >= _animations.length) return _buildElectrifyingGauge(key, value);
                                          return FadeTransition(opacity: _animations[index], child: _buildElectrifyingGauge(key, value));
                                        },
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ),
                          ),
                          if (_showResults)
                            Positioned(
                              left: 24,
                              right: 24,
                              bottom: 14,
                              child: _LiquidGlassPlanButton(
                                onPressed: () {
                                  Navigator.push(
                                    context,
                                    MaterialPageRoute(
                                      builder: (context) => FitnessGoalScreen(
                                        //results: _results,
                                        gender: _fetchedGender,
                                        weight: _fetchedWeight!,
                                        height: _fetchedHeight!,
                                        age: _fetchedAge!,
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ),
                        ],
                      ),
              ),
            ),
          if (_showIntro) _buildIntroOverlay(),
        ],
      ),
    );
  }

  Widget _buildIntroOverlay() {
    final screenWidth = MediaQuery.sizeOf(context).width;
    final glowSize = (screenWidth * 0.9).clamp(260.0, 400.0);

    return AnimatedBuilder(
      animation: _introController,
      builder: (context, child) {
        return Container(
          width: double.infinity,
          height: double.infinity,
          decoration: BoxDecoration(
            gradient: RadialGradient(
              center: Alignment.center,
              radius: 1.8,
              colors: [Colors.orange.shade900.withOpacity(0.6), Colors.black.withOpacity(0.9)],
            ),
          ),
          child: SafeArea(
            child: Stack(
              children: [
                Center(
                  child: Container(
                    width: glowSize,
                    height: glowSize,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: Colors.orange.withOpacity(0.1 * _glowAnimation.value),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.orange.withOpacity(0.6 * _glowAnimation.value),
                          blurRadius: 100 * _glowAnimation.value,
                          spreadRadius: 50 * _glowAnimation.value,
                        ),
                      ],
                    ),
                  ),
                ),
                Center(
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 24),
                    child: ScaleTransition(
                      scale: _scaleAnimation,
                      child: FadeTransition(
                        opacity: _fadeAnimation,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              'Heya! Welcome to Set Me Fit',
                              textAlign: TextAlign.center,
                              style: GoogleFonts.zenDots(
                                fontSize: (screenWidth * 0.08).clamp(24.0, 32.0),
                                fontWeight: FontWeight.bold,
                                color: Colors.orange.shade300,
                                shadows: [
                                  BoxShadow(color: Colors.orange.shade800, blurRadius: 30, spreadRadius: 5),
                                  BoxShadow(color: Colors.yellow.shade600, blurRadius: 15),
                                ],
                              ),
                            ),
                            const SizedBox(height: 20),
                            Text(
                              "I am Zain\nYour AI Planner",
                              textAlign: TextAlign.center,
                              style: GoogleFonts.zenDots(
                                fontSize: (screenWidth * 0.095).clamp(28.0, 40.0),
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                                height: 1.2,
                                shadows: [
                                  BoxShadow(color: Colors.orange.shade700, blurRadius: 40, spreadRadius: 8),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildElectrifyingGauge(String title, dynamic value) {
    bool isPercentage = title.contains('%') || title == 'Body Fat Rate (%)' || title == 'Body Moisture Rate (%)' || title == 'Subcutaneous Fat %';
    double progress = isPercentage ? (double.tryParse(value.toString()) ?? 0.0) / 100 : 0.5;
    progress = progress.clamp(0.0, 1.0);

    return Padding(
      padding: const EdgeInsets.only(bottom: 24.0),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final maxWidth = constraints.maxWidth;
          final gaugeSize = (maxWidth * 0.30).clamp(88.0, 118.0);
          final gap = (maxWidth * 0.055).clamp(14.0, 24.0);
          final labelFontSize = (maxWidth * 0.048).clamp(14.0, 18.0);
          final valueFontSize = (gaugeSize * 0.19).clamp(15.0, 22.0);

          return Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              SizedBox(
                width: gaugeSize,
                height: gaugeSize,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    CustomPaint(
                      size: Size(gaugeSize, gaugeSize),
                      painter: ElectrifyingGaugePainter(progress: progress),
                    ),
                    Padding(
                      padding: EdgeInsets.all(gaugeSize * 0.17),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          isPercentage ? '${(progress * 100).toStringAsFixed(0)}%' : value.toString(),
                          maxLines: 1,
                          textAlign: TextAlign.center,
                          style: GoogleFonts.zenDots(
                            fontSize: valueFontSize,
                            color: Colors.white,
                            fontWeight: FontWeight.bold,
                            shadows: [BoxShadow(color: Colors.orange.shade600, blurRadius: 8)],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(width: gap),
              Expanded(
                child: Text(
                  title,
                  softWrap: true,
                  style: GoogleFonts.zenDots(
                    fontSize: labelFontSize,
                    color: Colors.orange.shade400,
                    fontWeight: FontWeight.bold,
                    height: 1.25,
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class ElectrifyingGaugePainter extends CustomPainter {
  final double progress;

  ElectrifyingGaugePainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    final center = Offset(size.width / 2, size.height / 2);
    final radius = size.width / 2 - 8;

    // Background arc
    final bgPaint = Paint()
      ..color = Colors.grey.shade800
      ..style = PaintingStyle.stroke
      ..strokeWidth = 10;
    canvas.drawArc(Rect.fromCircle(center: center, radius: radius), -math.pi / 2, math.pi * 2, false, bgPaint);

    // Glow effect
    final glowPaint = Paint()
      ..color = Colors.orange.shade600
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, 12)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 12;
    canvas.drawArc(Rect.fromCircle(center: center, radius: radius), -math.pi / 2, math.pi * 2 * progress, false, glowPaint);

    // Progress arc
    final progressPaint = Paint()
      ..shader = LinearGradient(colors: [Colors.orange.shade400, Colors.orange.shade800]).createShader(Rect.fromCircle(center: center, radius: radius))
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round
      ..strokeWidth = 10;
    canvas.drawArc(Rect.fromCircle(center: center, radius: radius), -math.pi / 2, math.pi * 2 * progress, false, progressPaint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => true;
}

class _LiquidGlassPlanButton extends StatefulWidget {
  final VoidCallback onPressed;

  const _LiquidGlassPlanButton({required this.onPressed});

  @override
  State<_LiquidGlassPlanButton> createState() => _LiquidGlassPlanButtonState();
}

class _LiquidGlassPlanButtonState extends State<_LiquidGlassPlanButton> {
  bool _isPressed = false;

  @override
  Widget build(BuildContext context) {
    final borderRadius = BorderRadius.circular(16);

    return AnimatedScale(
      scale: _isPressed ? 0.97 : 1.0,
      duration: const Duration(milliseconds: 110),
      curve: Curves.easeOutCubic,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: borderRadius,
          boxShadow: [
            BoxShadow(
              color: Colors.orange.shade800.withValues(alpha: _isPressed ? 0.38 : 0.26),
              blurRadius: _isPressed ? 24 : 18,
              spreadRadius: _isPressed ? 1.5 : 0.5,
              offset: const Offset(0, 6),
            ),
            BoxShadow(
              color: Colors.black.withValues(alpha: 0.45),
              blurRadius: 14,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: borderRadius,
          child: BackdropFilter(
            filter: ImageFilter.blur(sigmaX: 14, sigmaY: 14),
            child: Stack(
              children: [
                AnimatedContainer(
                  duration: const Duration(milliseconds: 110),
                  decoration: BoxDecoration(
                    borderRadius: borderRadius,
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      stops: const [0.0, 0.22, 0.62, 1.0],
                      colors: [
                        Colors.white.withValues(alpha: _isPressed ? 0.22 : 0.16),
                        const Color(0xFF23160D).withValues(alpha: _isPressed ? 0.50 : 0.42),
                        Colors.black.withValues(alpha: _isPressed ? 0.54 : 0.46),
                        const Color(0xFF2E1404).withValues(alpha: _isPressed ? 0.50 : 0.42),
                      ],
                    ),
                    border: Border.all(
                      color: Color.lerp(
                        Colors.white,
                        Colors.orange.shade300,
                        0.45,
                      )!.withValues(alpha: _isPressed ? 0.52 : 0.34),
                      width: 1.1,
                    ),
                  ),
                  child: Material(
                    type: MaterialType.transparency,
                    child: InkWell(
                      borderRadius: borderRadius,
                      splashColor: Colors.orange.withValues(alpha: 0.16),
                      highlightColor: Colors.orange.withValues(alpha: 0.08),
                      onHighlightChanged: (pressed) {
                        if (_isPressed != pressed) {
                          setState(() => _isPressed = pressed);
                        }
                      },
                      onTap: widget.onPressed,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
                        child: Center(
                          child: FittedBox(
                            fit: BoxFit.scaleDown,
                            child: Text(
                              'GET STARTED WITH AI PLAN',
                              textAlign: TextAlign.center,
                              style: GoogleFonts.zenDots(
                                fontSize: 16,
                                color: Colors.orange.shade500,
                                fontWeight: FontWeight.bold,
                                shadows: [
                                  Shadow(
                                    color: Colors.black.withValues(alpha: 0.75),
                                    blurRadius: 8,
                                  ),
                                  Shadow(
                                    color: Colors.orange.shade800.withValues(alpha: 0.5),
                                    blurRadius: 12,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                // Glossy top-edge specular highlight
                Positioned(
                  top: 0.8,
                  left: 16,
                  right: 16,
                  height: 1.2,
                  child: IgnorePointer(
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          colors: [
                            Colors.transparent,
                            Colors.white.withValues(alpha: 0.42),
                            Colors.orange.shade200.withValues(alpha: 0.35),
                            Colors.white.withValues(alpha: 0.42),
                            Colors.transparent,
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}