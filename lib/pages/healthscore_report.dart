import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'dart:math' as math;
import '/providers/health_score_engine.dart';
import 'home_page.dart';

class ScoreCalculator extends ConsumerStatefulWidget {
  const ScoreCalculator({super.key});

  @override
  ConsumerState<ScoreCalculator> createState() => _ScoreCalculatorState();
}

class _ScoreCalculatorState extends ConsumerState<ScoreCalculator> with SingleTickerProviderStateMixin {
  late AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 15),
    )..repeat();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dataAsync = ref.watch(healthDataStreamProvider);
    final breakdownAsync = ref.watch(healthScoreBreakdownProvider);

    return Scaffold(
      backgroundColor: const Color(0xFF050505),
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        title: const Text("Detailed Clinical Report", style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
        backgroundColor: Colors.transparent,
        elevation: 0,
        iconTheme: const IconThemeData(color: Colors.white),
      ),
      body: Stack(
        children: [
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
          dataAsync.when(
            loading: () => const Center(child: CircularProgressIndicator(color: Colors.cyanAccent)),
            error: (err, stack) => Center(child: Text("Error: $err", style: const TextStyle(color: Colors.white))),
            data: (data) {
              final breakdown = breakdownAsync.valueOrNull;
              final double? currentScore = breakdown?.finalScore;
              final flags = breakdown?.wellnessInsights ?? const ['Loading insights...'];
              final plan = breakdown?.wellnessSuggestions ?? const ['Keep logging consistently.'];

              return SafeArea(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    children: [
                      _buildScoreHeader(currentScore),
                      const SizedBox(height: 20),

                      _sectionTitle("Wellness Observations"),
                      _insightBox(flags, Colors.redAccent),

                      const SizedBox(height: 12),
                      _sectionTitle("Suggested Wellness Focus"),
                      _insightBox(plan, Colors.greenAccent),

                      const SizedBox(height: 24),
                      _sectionTitle("Category Breakdown (${breakdown?.overallCoveragePercent.toStringAsFixed(0) ?? 0}% Coverage)"),

                      _dataSummaryCard("Activity & Movement", [
                        "Steps: ${data['activity']['steps'] ?? 'Missing'}",
                        "Gym: ${data['activity']['gym_min'] ?? '--'}m",
                        "Yoga: ${data['activity']['yoga_min'] ?? '--'}m",
                      ], Icons.run_circle_outlined, const Color(0xFF4CAF50)),

                      _dataSummaryCard("Wellbeing & Sleep", [
                        "Sleep: ${data['wellbeing']['sleep_hours'] ?? 'Missing'} hrs",
                        "Meditation: ${data['wellbeing']['meditation_min'] ?? '--'}m",
                        "Mood: ${data['wellbeing']['happiness_mood'] ?? 'Missing'}",
                      ], Icons.psychology_outlined, const Color(0xFF9C27B0)),

                      _dataSummaryCard("Diet & Habits", [
                        "Calories: ${data['diet']['total_calories'] ?? 'Missing'}",
                        "Protein: ${data['diet']['total_protein'] ?? '--'}",
                        "Carbs: ${data['diet']['total_carbs'] ?? '--'}",
                        "Fat: ${data['diet']['total_fat'] ?? '--'}",
                      ], Icons.fastfood_outlined, const Color(0xFFFBC02D)),

                      _dataSummaryCard("Medical Vitals", [
                        "Sugar: ${data['vitals']['sugar'] ?? 'Missing'}",
                        "BP: ${data['vitals']['systolic'] != null ? "${data['vitals']['systolic']}/${data['vitals']['diastolic']}" : 'Missing'}",
                        "HbA1c: ${data['vitals']['hba1c'] ?? 'Missing'}",
                      ], Icons.volunteer_activism_outlined, const Color(0xFFE53935)),

                      _dataSummaryCard("Tongue Observations", [
                        "Color: ${data['tongue']['color'] ?? 'Missing'}",
                        "Coat: ${data['tongue']['coating'] ?? 'Missing'}",
                        "Cracks: ${data['tongue']['cracks'] ?? 'Missing'}",
                      ], Icons.face, const Color(0xFF00ACC1)),

                      const SizedBox(height: 30),
                      ElevatedButton.icon(
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size(double.infinity, 60),
                          backgroundColor: const Color(0xFF1A1A1A),
                          side: BorderSide(color: Colors.white.withOpacity(0.2)),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                        ),
                        onPressed: () => _printPdf(currentScore, flags, plan, data),
                        icon: const Icon(Icons.picture_as_pdf, color: Colors.white),
                        label: const Text("DOWNLOAD FULL MEDICAL PDF",
                            style: TextStyle(color: Colors.white, fontWeight: FontWeight.bold)),
                      ),
                      const SizedBox(height: 40),
                    ],
                  ),
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildScoreHeader(double? score) {
    bool isNil = score == null;
    Color color = isNil ? Colors.grey : (score > 750 ? Colors.green : (score > 500 ? Colors.orange : Colors.red));

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 20),
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [color, color.withOpacity(0.8)]),
        borderRadius: BorderRadius.circular(24),
        boxShadow: [BoxShadow(color: color.withOpacity(0.4), blurRadius: 20, offset: const Offset(0, 8))],
      ),
      child: Column(
        children: [
          const Text("TOTAL HEALTH INDEX", style: TextStyle(color: Colors.white70, fontWeight: FontWeight.w600, letterSpacing: 1.2)),
          Text(isNil ? "---" : score.round().toString(), style: const TextStyle(fontSize: 84, color: Colors.white, fontWeight: FontWeight.w900)),
          Text(isNil ? "Start Logging to Get Personalised Report" : _getRatingText(score), style: const TextStyle(color: Colors.white, fontSize: 18, fontWeight: FontWeight.bold)),
        ],
      ),
    );
  }

  Widget _dataSummaryCard(String title, List<String> values, IconData icon, Color accentColor) {
    return Container(
      margin: const EdgeInsets.only(bottom: 12),
      decoration: BoxDecoration(
        color: Colors.white.withOpacity(0.08),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Colors.white.withOpacity(0.05)),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(color: accentColor.withOpacity(0.15), shape: BoxShape.circle),
          child: Icon(icon, color: accentColor, size: 24),
        ),
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.bold, fontSize: 15, color: Colors.white)),
        subtitle: Padding(
          padding: const EdgeInsets.only(top: 6.0),
          child: Text(values.join("  •  "), style: const TextStyle(color: Colors.white60, fontSize: 13)),
        ),
      ),
    );
  }

  Widget _insightBox(List<String> items, Color color) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: color.withOpacity(0.08),
        borderRadius: BorderRadius.circular(15),
        border: Border.all(color: color.withOpacity(0.2)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: items.map((e) => Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Padding(padding: const EdgeInsets.only(top: 2), child: Icon(Icons.emergency_outlined, size: 14, color: color)),
            const SizedBox(width: 8),
            Expanded(child: Text(e, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w500, color: Colors.white))),
          ]),
        )).toList(),
      ),
    );
  }

  Widget _sectionTitle(String title) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 12.0, horizontal: 4),
    child: Text(title, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold, color: Colors.white70)),
  );

  String _getRatingText(double s) => s > 750 ? "OPTIMAL WELLNESS" : (s > 500 ? "MODERATE BALANCE" : "NEEDS ATTENTION");

  Future<void> _printPdf(double? score, List<String> flags, List<String> plan, Map<String, dynamic> data) async {
    final pdf = pw.Document();
    pdf.addPage(pw.Page(
      pageFormat: PdfPageFormat.a4,
      build: (pw.Context context) => pw.Padding(
        padding: const pw.EdgeInsets.all(32),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: [
            pw.Text("SETMEFIT WELLNESS REPORT", style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold)),
            pw.SizedBox(height: 10),
            pw.Divider(thickness: 2),
            pw.SizedBox(height: 20),
            pw.Row(mainAxisAlignment: pw.MainAxisAlignment.spaceBetween, children: [
              pw.Text("Health Index Score: ${score == null || score <= 0 ? '---' : score.round()} / 1000"),
              pw.Text("Status: ${score == null || score <= 0 ? 'NO DATA' : _getRatingText(score)}"),
            ]),
            pw.SizedBox(height: 30),
            pw.Text("Wellness Observations:", style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
            ...flags.map((f) => pw.Bullet(text: f, style: const pw.TextStyle(fontSize: 10))),
            pw.SizedBox(height: 25),
            pw.Text("Suggested Wellness Focus:", style: pw.TextStyle(fontWeight: pw.FontWeight.bold)),
            ...plan.map((p) => pw.Bullet(text: p, style: const pw.TextStyle(fontSize: 10))),
          ],
        ),
      ),
    ));
    await Printing.layoutPdf(onLayout: (f) => pdf.save());
  }
}
