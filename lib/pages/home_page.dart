import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'dart:math' as math;
import 'wheel.dart';
import 'health_activity_page.dart';
import 'diet_page.dart';
import 'medical_vitals_page.dart';
import 'wellbeing_ui.dart';
import 'tongue.dart';
import 'chat_page.dart';
import 'healthscore_report.dart';
import '/models/health_score_models.dart';
import '/providers/health_score_engine.dart';
import '/providers/profile_provider.dart';
import '/features/workout/presentation/workout_screen.dart';

class HomePage extends ConsumerStatefulWidget {
  final bool useGradientBackground;
  const HomePage({super.key, this.useGradientBackground = true});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> with SingleTickerProviderStateMixin {
  int selectedIndex = 2;
  late AnimationController _controller;

  final labels = ['Activities', 'Well-Being', 'Diet', 'Medical', 'Tongue'];
  final icons = [
    Icons.directions_run_rounded,
    Icons.self_improvement_rounded,
    Icons.restaurant_rounded,
    Icons.monitor_heart_rounded,
    Icons.spa_rounded,
  ];

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 15), // Slower for premium feel
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _refreshHealthScoreData() {
    ref.invalidate(normalizedHealthDataProvider);
    ref.invalidate(initialHealthScoreProvider);
    ref.read(userProfileProvider.notifier).refresh();
  }

  void _onSliceTap(int idx) {
    setState(() => selectedIndex = idx);
    final List<Widget> pages = [
      ActivityTrackingPage(),
      const WellbeingPage(),
      const DietAppDemo(),
      const VitalsPage(),
      const TongueDashboardPage(),
    ];
    Navigator.of(context).push(
      MaterialPageRoute(builder: (_) => pages[idx]),
    ).then((_) => _refreshHealthScoreData());
  }

  @override
  Widget build(BuildContext context) {
    final profileAsync = ref.watch(userProfileProvider);
    final breakdownAsync = ref.watch(healthScoreBreakdownProvider);
    final dataAsync = ref.watch(normalizedHealthDataProvider);
    final breakdown = breakdownAsync.valueOrNull;
    final normalized = dataAsync.valueOrNull ?? const NormalizedHealthData();
    final double? finalScore = breakdown?.finalScore;
    final double result = finalScore ?? 0.0;

    final width = MediaQuery.of(context).size.width;
    final wheelSize = (width * 0.72).clamp(250.0, 300.0);

    return Scaffold(
      backgroundColor: const Color(0xFF050505), // Deeper Black
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        centerTitle: false, // Ensures text stays on the left
        title: RichText(
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          text: TextSpan(
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 20,
              color: Colors.white,
              fontFamily: 'Inter',
            ),
            children: [
              const TextSpan(text: 'Hello, '),
              profileAsync.when(
                loading: () => const WidgetSpan(
                  alignment: PlaceholderAlignment.middle,
                  child: SizedBox(
                    width: 14,
                    height: 14,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.cyanAccent,
                    ),
                  ),
                ),
                error: (_, __) => const TextSpan(
                  text: 'there',
                  style: TextStyle(color: Colors.cyanAccent),
                ),
                data: (profile) {
                  final rawNick = profile?['nickname']?.toString().trim();
                  final display =
                      (rawNick != null && rawNick.isNotEmpty) ? rawNick : 'there';
                  return TextSpan(
                    text: display,
                    style: const TextStyle(color: Colors.cyanAccent),
                  );
                },
              ),
              const TextSpan(text: '! 😊👋'),
            ],
          ),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 14.0),
            child: GestureDetector(
              onTap: () {
                Navigator.push(context, MaterialPageRoute(builder: (_) => const ScoreCalculator()))
                    .then((_) => _refreshHealthScoreData());
              },
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(20),
                    boxShadow: [BoxShadow(color: const Color(0xFF37CD58).withOpacity(0.4), blurRadius: 12)],
                    gradient: const LinearGradient(colors: [Color(0xFF7DF57A), Color(0xFF37CD58)])),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(finalScore != null ? '${finalScore.round()} Score' : '-- Score',
                        style: const TextStyle(color: Colors.black, fontWeight: FontWeight.bold)),
                    const SizedBox(width: 4),
                    const Icon(Icons.arrow_forward_ios, size: 10, color: Colors.black54),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      body: Stack(
        children: [
          // ULTIMATE NEON BACKGROUND
          Positioned.fill(
            child: AnimatedBuilder(
              animation: _controller,
              builder: (context, child) {
                return CustomPaint(
                  painter: UltimateNeonPainter(_controller.value),
                );
              },
            ),
          ),
          SafeArea(
            bottom: false,
            child: RefreshIndicator(
              onRefresh: () async {
                ref.invalidate(initialHealthScoreProvider);
                await Future.wait([
                  ref.read(userProfileProvider.notifier).refresh(),
                  ref.refresh(normalizedHealthDataProvider.future),
                ]);
              },
              child: SingleChildScrollView(
                physics: const AlwaysScrollableScrollPhysics(),
                child: Column(
                  children: [
                    const SizedBox(height: 10),
                    SizedBox(
                      height: wheelSize + 16,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 16.0),
                        child: WheelWithCenter(
                          diameter: wheelSize,
                          labels: labels,
                          icons: icons,
                          visibleScore: result,
                          delta: 0,
                          minScore: 250,
                          maxScore: 1000,
                          selectedIndex: selectedIndex,
                          onSliceTap: _onSliceTap,
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    _healthStatsGraph(normalized, breakdown, width),
                    const SizedBox(height: 20),
                    _healthStatsGraph(stepCount, sleepHours, calConsumed, bpValue, tongueColor, width),
                    const SizedBox(height: 115),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: Padding(
        padding: const EdgeInsets.only(bottom: 96),
        child: FloatingActionButton(
          heroTag: 'chat_page_fab',
          onPressed: () => Navigator.push(context, MaterialPageRoute(builder: (_) => const ChatPage())),
          backgroundColor: const Color(0xFF1A1A1A),
          elevation: 10,
          shape: CircleBorder(side: BorderSide(color: Colors.blueAccent.withOpacity(0.4), width: 1.5)),
          child: const Icon(Icons.chat_bubble_outline, color: Colors.white),
        ),
      ),
    );
  }
  Widget _healthStatsGraph(NormalizedHealthData normalized, HealthScoreBreakdown? breakdown, double screenWidth) {
    final ValueNotifier<int> activeIndex = ValueNotifier<int>(0);
    final targets = normalized.targetsRaw;
    final double tCal = (targets['target_calories'] ?? 2000).toDouble();
    final double tSleep = (targets['target_sleep'] ?? 8).toDouble();
    final double tSteps = (targets['target_steps'] ?? 10000).toDouble();

    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 24, vertical: 8),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.05),
        borderRadius: BorderRadius.circular(32),
        border: Border.all(color: Colors.white.withOpacity(0.15), width: 1.5),
        boxShadow: [BoxShadow(color: Colors.black.withOpacity(0.3), blurRadius: 40, offset: const Offset(0, 20))],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  gradient: const LinearGradient(colors: [Color(0xFF6366F1), Color(0xFF4F46E5)]),
                  borderRadius: BorderRadius.circular(20),
                  boxShadow: [BoxShadow(color: const Color(0xFF6366F1).withOpacity(0.4), blurRadius: 25)],
                ),
                child: const Icon(Icons.route_rounded, color: Colors.white, size: 22),
              ),
              const SizedBox(width: 18),
              const Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text('PERFORMANCE TRACKER', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w900, color: Colors.white, letterSpacing: 1)),
                    Text('Current Report Card • Synchronized Engine', style: TextStyle(fontSize: 12, color: Colors.white60, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 20),

          // TAB SELECTOR
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            physics: const BouncingScrollPhysics(),
            child: ValueListenableBuilder<int>(
              valueListenable: activeIndex,
              builder: (context, current, _) {
                final cats = ['Activity', 'Wellbeing', 'Diet', 'Vitals', 'Tongue'];
                final ics = [Icons.directions_run, Icons.nights_stay, Icons.restaurant, Icons.monitor_heart, Icons.lens_blur];
                final cols = [const Color(0xFF6366F1), const Color(0xFF8B5CF6), const Color(0xFF0EA5E9), const Color(0xFFEC4899), const Color(0xFF84CC16)];

                return Row(
                  children: List.generate(5, (i) {
                    bool isSelected = current == i;
                    return GestureDetector(
                      onTap: () => activeIndex.value = i,
                      child: AnimatedContainer(
                        duration: const Duration(milliseconds: 250),
                        margin: const EdgeInsets.only(right: 10),
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
                        decoration: BoxDecoration(
                          color: isSelected ? cols[i] : Colors.white.withOpacity(0.05),
                          borderRadius: BorderRadius.circular(16),
                          border: Border.all(color: isSelected ? cols[i] : Colors.white.withOpacity(0.1), width: 1),
                        ),
                        child: Row(
                          children: [
                            Icon(ics[i], color: isSelected ? Colors.white : Colors.white38, size: 16),
                            if (isSelected) const SizedBox(width: 8),
                            if (isSelected) Text(cats[i], style: const TextStyle(color: Colors.white, fontWeight: FontWeight.bold, fontSize: 12)),
                          ],
                        ),
                      ),
                    );
                  }),
                );
              },
            ),
          ),
          const SizedBox(height: 22),

          ValueListenableBuilder<int>(
            valueListenable: activeIndex,
            builder: (context, selectedIdx, _) {
              return _buildPitstopRoadmapJourney(
                normalized: normalized,
                breakdown: breakdown,
                targetCal: tCal,
                targetSleep: tSleep,
                targetSteps: tSteps,
                selectedIndex: selectedIdx,
              );
            },
          ),
        ],
      ),
    );
  }
  Widget _buildPitstopRoadmapJourney({
    required NormalizedHealthData normalized,
    required HealthScoreBreakdown? breakdown,
    required double targetCal, required double targetSleep, required double targetSteps,
    required int selectedIndex,
  }) {
    final categories = ['Activity', 'Wellbeing', 'Diet', 'Vitals', 'Tongue'];
    final icons = [Icons.directions_run, Icons.nights_stay, Icons.restaurant, Icons.monitor_heart, Icons.lens_blur];
    final pages = [ActivityTrackingPage(), const WellbeingPage(), const DietAppDemo(), const VitalsPage(), const TongueDashboardPage()];
    final pitstopColors = [const Color(0xFF6366F1), const Color(0xFF8B5CF6), const Color(0xFF0EA5E9), const Color(0xFFEC4899), const Color(0xFF84CC16)];

    return Column(
      children: [
        Container(
          height: 6,
          decoration: BoxDecoration(
            gradient: const LinearGradient(colors: [Color(0xFF374151), Color(0xFF1F2937), Color(0xFF111827)]),
            borderRadius: BorderRadius.circular(3),
          ),
        ),
        const SizedBox(height: 20),

        AnimatedSwitcher(
          duration: const Duration(milliseconds: 300),
          child: _buildSingleRoadmapCard(
            key: ValueKey<int>(selectedIndex),
            index: selectedIndex,
            categories: categories,
            icons: icons,
            pages: pages,
            pitstopColors: pitstopColors,
            normalized: normalized,
            breakdown: breakdown,
            targetSteps: targetSteps,
            targetSleep: targetSleep,
            targetCal: targetCal,
          ),
        ),
      ],
    );
  }

  Widget _buildSingleRoadmapCard({
    required Key key,
    required int index,
    required List<String> categories,
    required List<IconData> icons,
    required List<Widget> pages,
    required List<Color> pitstopColors,
    required NormalizedHealthData normalized,
    required HealthScoreBreakdown? breakdown,
    required double targetSteps, required double targetSleep, required double targetCal,
  }) {
    final CategoryScoreBreakdown? cat = breakdown?.categories[index];
    final act = normalized.activity;
    final wb = normalized.wellbeing;
    final dt = normalized.diet;
    final vt = normalized.vitals;
    final tg = normalized.tongue;

    String actual = ""; String target = "";
    Map<String, String> dataStrip = {};

    if (index == 0) {
      actual = act.steps.isValid ? "${act.steps.value!.round()} Steps" : "No Data";
      target = "${targetSteps.toInt()}";
      dataStrip = {
        "Gym": act.gymMinutes.isValid ? "${act.gymMinutes.value!.round()}m" : "--",
        "Yoga": act.yogaMinutes.isValid ? "${act.yogaMinutes.value!.round()}m" : "--",
        "Running": act.runMinutes.isValid ? "${act.runMinutes.value!.round()}m" : "--",
        "Sports": act.sportsMinutes.isValid ? "${act.sportsMinutes.value!.round()}m" : "--",
      };
    } else if (index == 1) {
      actual = wb.sleepHours.isValid ? "${wb.sleepHours.value!.toStringAsFixed(1)} H" : "No Data";
      target = "${targetSleep.toInt()} H";
      dataStrip = {
        "Meditation": wb.meditationMinutes.isValid ? "${wb.meditationMinutes.value!.round()}m" : "--",
        "Mood": wb.happinessMood.isValid ? wb.happinessMood.value! : "Missing",
        "Music": wb.musicMinutes.isValid ? "${wb.musicMinutes.value!.round()}m" : "--",
        "Hobby": wb.hobbyLevel.isValid ? wb.hobbyLevel.value! : "Missing",
      };
    } else if (index == 2) {
      actual = dt.calories.isValid ? "${dt.calories.value!.round()} Kcal" : "No Data";
      target = "${targetCal.toInt()}";
      dataStrip = {
        "Protein": dt.protein.isValid ? "${dt.protein.value!.round()}g" : "--",
        "Carbs": dt.carbs.isValid ? "${dt.carbs.value!.round()}g" : "--",
        "Fat": dt.fat.isValid ? "${dt.fat.value!.round()}g" : "--",
      };
    } else if (index == 3) {
      actual = (vt.systolic.isValid && vt.diastolic.isValid)
          ? "${vt.systolic.value!.round()}/${vt.diastolic.value!.round()}"
          : "Pending";
      target = "120/80";
      dataStrip = {
        "Sugar": vt.sugar.isValid ? "${vt.sugar.value!.round()} mg" : "--",
        "Pulse": vt.pulse.isValid ? "${vt.pulse.value!.round()} bpm" : "--",
        "HB": vt.hb.isValid ? "${vt.hb.value!.toStringAsFixed(1)} g/dL" : "--",
        "Gastric": vt.gastricSeverity.isValid ? vt.gastricSeverity.value! : "Missing",
      };
    } else {
      final tScore = breakdown?.tongueScoreOutOf100;
      actual = tg.color.isValid ? tg.color.value! : "Not Checked";
      target = "Normal Pink";
      dataStrip = {
        "Tongue Score": tScore != null ? "$tScore/100" : "--/100",
        "Coating": tg.coating.isValid ? tg.coating.value! : "Missing",
        "Cracks": tg.cracks.isValid ? tg.cracks.value! : "Missing",
        "Moisture": tg.moisture.isValid ? tg.moisture.value! : "Missing",
      };
    }

    final double percent = (cat?.percentOfMax ?? 0.0).clamp(0.0, 1.0);
    String verdict; Color statusColor;
    if (cat == null || !cat.hasData) { verdict = "NO DATA"; statusColor = Colors.white54; }
    else if (percent >= 0.9) { verdict = "EXCELLENT"; statusColor = const Color(0xFF059669); }
    else if (percent >= 0.75) { verdict = "VERY GOOD"; statusColor = const Color(0xFF10B981); }
    else if (percent >= 0.5) { verdict = "GOOD"; statusColor = const Color(0xFFD97706); }
    else { verdict = "NEEDS FOCUS"; statusColor = const Color(0xFFB91C1C); }

    return Builder(
      key: key,
      builder: (context) => Padding(
        padding: const EdgeInsets.only(bottom: 12),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => Navigator.push(context, MaterialPageRoute(builder: (context) => pages[index])).then((_) => _refreshHealthScoreData()),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Column(
                children: [
                  Container(width: 4, height: 90, decoration: BoxDecoration(color: pitstopColors[index].withOpacity(0.3), borderRadius: BorderRadius.circular(2))),
                  Transform.rotate(
                    angle: 0.2,
                    child: Container(
                      width: 36, height: 28,
                      decoration: BoxDecoration(color: pitstopColors[index], borderRadius: BorderRadius.circular(6), boxShadow: [BoxShadow(color: pitstopColors[index].withOpacity(0.5), blurRadius: 15)]),
                      child: Icon(icons[index], color: Colors.white, size: 16),
                    ),
                  ),
                ],
              ),
              const SizedBox(width: 24),
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white.withOpacity(0.02),
                    borderRadius: BorderRadius.circular(28),
                    border: Border.all(color: pitstopColors[index].withOpacity(0.15), width: 1.5),
                    boxShadow: [BoxShadow(color: statusColor.withOpacity(0.1), blurRadius: 16, offset: const Offset(0, 8))],
                  ),
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(28),
                    child: Column(
                      children: [
                        Padding(
                          padding: const EdgeInsets.all(20),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                                children: [
                                  Text(categories[index].toUpperCase(), style: TextStyle(fontSize: 11, fontWeight: FontWeight.w900, color: pitstopColors[index], letterSpacing: 1.2)),
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                      decoration: BoxDecoration(color: statusColor.withOpacity(0.1), borderRadius: BorderRadius.circular(8)),
                                      child: Text("${(percent * 100).toInt()}% - $verdict", maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(color: statusColor, fontSize: 10, fontWeight: FontWeight.w900)),
                                    ),
                                  ),
                                ],
                              ),
                              const SizedBox(height: 16),
                              Row(
                                children: [
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment: CrossAxisAlignment.start,
                                      children: [
                                        const Text('YOURS', style: TextStyle(fontSize: 10, color: Colors.white38, fontWeight: FontWeight.bold)),
                                        Text(actual, style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.w900)),
                                      ],
                                    ),
                                  ),
                                  Column(
                                    crossAxisAlignment: CrossAxisAlignment.end,
                                    children: [
                                      const Text('TARGET', style: TextStyle(fontSize: 10, color: Colors.white, fontWeight: FontWeight.bold)),
                                      Text(target, style: TextStyle(color: pitstopColors[index], fontSize: 15, fontWeight: FontWeight.w900)),
                                    ],
                                  ),
                                ],
                              ),
                              if (dataStrip.isNotEmpty)
                                Padding(
                                  padding: const EdgeInsets.only(top: 14),
                                  child: SingleChildScrollView(
                                    scrollDirection: Axis.horizontal,
                                    physics: const BouncingScrollPhysics(),
                                    child: Row(
                                      children: dataStrip.entries.map((e) {
                                        bool isActivityCard = index == 0;

                                        return GestureDetector(
                                          onTap: isActivityCard ? () {
                                            if (e.key == "Running") {
                                              _showWorkoutSelectionDialog(context);
                                            } else {
                                              ScaffoldMessenger.of(context).showSnackBar(
                                                  SnackBar(content: Text("${e.key} tracking coming soon!"))
                                              );
                                            }
                                          } : null,
                                          child: Container(
                                            margin: const EdgeInsets.only(right: 8),
                                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                                            decoration: BoxDecoration(
                                              color: isActivityCard
                                                  ? Colors.blueAccent.withOpacity(0.15)
                                                  : Colors.white.withOpacity(0.04),
                                              borderRadius: BorderRadius.circular(10),
                                              border: isActivityCard
                                                  ? Border.all(color: Colors.blueAccent.withOpacity(0.4))
                                                  : null,
                                            ),
                                            child: Row(
                                              children: [
                                                if (isActivityCard)
                                                  const Padding(
                                                    padding: EdgeInsets.only(right: 4),
                                                    child: Icon(Icons.play_circle_outline, color: Colors.cyanAccent, size: 12),
                                                  ),
                                                Text("${e.key}: ${e.value}",
                                                    style: TextStyle(
                                                        color: isActivityCard ? Colors.white : Colors.white70,
                                                        fontSize: 9,
                                                        fontWeight: FontWeight.bold
                                                    )
                                                ),
                                              ],
                                            ),
                                          ),
                                        );
                                      }).toList(),
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                        Container(
                          height: 4, width: double.infinity,
                          decoration: BoxDecoration(color: Colors.white.withOpacity(0.05)),
                          child: FractionallySizedBox(
                            alignment: Alignment.centerLeft,
                            widthFactor: percent,
                            child: Container(decoration: BoxDecoration(color: statusColor, boxShadow: [BoxShadow(color: statusColor.withOpacity(0.4), blurRadius: 6)])),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // --- POPUP DIALOG FOR WORKOUT SELECTION ---
  void _showWorkoutSelectionDialog(BuildContext context) {
    showDialog(
      context: context,
      builder: (BuildContext context) {
        return AlertDialog(
          backgroundColor: const Color(0xFF1A1A1A),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: const Text("Track Activity", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _dialogOption(context, "Track Run", Icons.directions_run, Colors.orange, "run_data"),
              const SizedBox(height: 10),
              _dialogOption(context, "Track Jog", Icons.directions_walk, Colors.purple, "jog_data"),
            ],
          ),
        );
      },
    );
  }

  Widget _dialogOption(BuildContext context, String title, IconData icon, Color color, String activityType) {
    return ListTile(
      leading: Icon(icon, color: color),
      title: Text(title, style: const TextStyle(color: Colors.white70)),
      tileColor: Colors.white.withOpacity(0.05),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      onTap: () {
        Navigator.pop(context);
        Navigator.push(
          context,
          MaterialPageRoute(builder: (context) => WorkoutScreen(activityType: activityType)),
        ).then((_) => _refreshHealthScoreData());
      },
    );
  }
}

class UltimateNeonPainter extends CustomPainter {
  final double progress;
  UltimateNeonPainter(this.progress);

  @override
  void paint(Canvas canvas, Size size) {
    final random = math.Random(42); // Fixed seed for consistent star placement

    // 1. Draw Deep Space Background
    final paint = Paint()..style = PaintingStyle.fill;
    final bgRect = Rect.fromLTWH(0, 0, size.width, size.height);
    paint.shader = RadialGradient(
      center: const Alignment(0, -0.5),
      colors: [const Color(0xFF0F172A), const Color(0xFF020617), Colors.black],
      radius: 1.2,
    ).createShader(bgRect);
    canvas.drawRect(bgRect, paint);

    // 2. Draw Pulsing Stars (Micro-effects)
    for (int i = 0; i < 40; i++) {
      final x = random.nextDouble() * size.width;
      final y = random.nextDouble() * size.height;
      final starAlpha = (math.sin(progress * 2 * math.pi + random.nextDouble() * 10) + 1) / 2;
      canvas.drawCircle(Offset(x, y), 0.8, Paint()..color = Colors.white.withOpacity(starAlpha * 0.4));
    }

    // 3. Draw Neon Comets (Streaks)
    final cometColors = [const Color(0xFF3B82F6), const Color(0xFF10B981), const Color(0xFFEF4444)];
    for (int i = 0; i < 3; i++) {
      final cometPaint = Paint()
        ..strokeWidth = 2
        ..shader = LinearGradient(
          colors: [cometColors[i].withOpacity(0), cometColors[i].withOpacity(0.5), cometColors[i].withOpacity(0)],
        ).createShader(Rect.fromLTWH(0, 0, size.width, size.height));

      double cometX = (progress * size.width * 1.5 + (i * 200)) % (size.width + 300) - 150;
      double cometY = size.height * (0.2 + (i * 0.25));
      canvas.drawLine(Offset(cometX, cometY), Offset(cometX + 100, cometY - 40), cometPaint);
    }

    // 4. Draw Premium Electric Waves
    final waveColors = [
      const Color(0xFF1E3A8A), // Navy Blue
      const Color(0xFF064E3B), // Dark Emerald
      const Color(0xFF7F1D1D), // Dark Red
    ];

    for (int i = 0; i < 3; i++) {
      final path = Path();
      final wavePaint = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0
        ..color = waveColors[i].withOpacity(0.3)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 8); // Neon Glow

      double yOffset = size.height * (0.4 + (i * 0.15));
      path.moveTo(0, yOffset);

      for (double x = 0; x <= size.width; x += 5) {
        double angle = (x / size.width * 1.5 * math.pi) + (progress * 2 * math.pi) + (i * math.pi / 3);
        double y = yOffset + math.sin(angle) * 35;
        path.lineTo(x, y);
      }
      canvas.drawPath(path, wavePaint);

      // Core bright line of the wave
      canvas.drawPath(path, Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 0.8
        ..color = waveColors[i].withOpacity(0.6));
    }
  }

  @override
  bool shouldRepaint(UltimateNeonPainter oldDelegate) => true;
}