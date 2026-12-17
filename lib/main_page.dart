import 'dart:ui';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'aiplanpages/body_results_screen.dart';
import 'pages/calculator_ui.dart';
import 'pages/home_page.dart';
import 'pages/user_profile.dart';
import 'pages/calculator_ui.dart';
import 'aiplanpages/body_results_screen.dart';
import 'features/flashfit/presentation/flashfit_home_screen.dart';

class MainPage extends ConsumerStatefulWidget {
  final int initialIndex;
  const MainPage({super.key, this.initialIndex = 0});

  @override
  ConsumerState<MainPage> createState() => _MainPageState();
}

class _MainPageState extends ConsumerState<MainPage> {
  late int _selectedIndex;

  @override
  void initState() {
    super.initState();
    _selectedIndex = widget.initialIndex;
  }

  late final List<AnimationController> _bounceControllers;
  late final List<Animation<double>> _bounceAnimations;
  late final AnimationController _fadeController;
  late final Animation<double> _fadeAnimation;
  late final AnimationController _pulseController;
  late final Animation<double> _pulseAnimation;

  static const List<_NavItem> _items = [
    _NavItem(icon: Icons.home_rounded, label: 'Home', color: _kBlue),
    _NavItem(
      icon: Icons.auto_awesome_rounded,
      label: 'AI Plan',
      color: _kPurple,
    ),
    _NavItem(
      icon: Icons.calculate_rounded,
      label: 'Calculator',
      color: _kGreen,
    ),
    _NavItem(icon: Icons.person_rounded, label: 'Profile', color: _kOrange),
  ];

  final List<Widget> _pages = const [
    HomePage(),
    BodyResultsScreen(),
    const FlashFitHomeScreen(),
    CalculatorHome(),
    UserProfilePage(),
  ];

  @override
  void initState() {
    super.initState();

    _bounceControllers = List.generate(
      _items.length,
      (_) => AnimationController(
        vsync: this,
        duration: const Duration(milliseconds: 110),
      ),
    );

    _bounceAnimations = _bounceControllers
        .map(
          (controller) => Tween<double>(begin: 1.0, end: 0.86).animate(
            CurvedAnimation(parent: controller, curve: Curves.easeOut),
          ),
        )
        .toList();

    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 200),
      value: 1.0,
    );
    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: Curves.easeOut,
    );

    _pulseController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1600),
    )..repeat(reverse: true);

    _pulseAnimation = Tween<double>(begin: 0.65, end: 1.0).animate(
      CurvedAnimation(parent: _pulseController, curve: Curves.easeInOut),
    );
  }

  @override
  void dispose() {
    for (final controller in _bounceControllers) {
      controller.dispose();
    }
    _fadeController.dispose();
    _pulseController.dispose();
    super.dispose();
  }

  Future<void> _onTap(int index) async {
    if (index == _selectedIndex) return;

    HapticFeedback.selectionClick();
    _bounceControllers[index]
        .forward()
        .then((_) => _bounceControllers[index].reverse());

    await _fadeController.reverse();
    if (!mounted) return;

    setState(() => _selectedIndex = index);
    _fadeController.forward();

    if (index == 0) {
      ref.read(homeProvider.notifier).loadWater();
    }
  }

  @override
  Widget build(BuildContext context) {
    final safeBottom = MediaQuery.of(context).padding.bottom;

    return Scaffold(
      backgroundColor: Colors.transparent,
      extendBody: true,
      body: Stack(
        children: [
          Positioned.fill(
            child: FadeTransition(
              opacity: _fadeAnimation,
              child: _pages[_selectedIndex],
            ),
          ),
          Positioned(
            left: _kNavSideGap,
            right: _kNavSideGap,
            bottom: _kNavBottomGap + safeBottom,
            height: _kNavH,
            child: _GlassNavBar(
              items: _items,
              selectedIndex: _selectedIndex,
              bounceAnimations: _bounceAnimations,
              pulseAnimation: _pulseAnimation,
              onTap: _onTap,
            ),
          ),
        ],
      ),
    );
  }
}

    return Expanded(
      flex: 4,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _onItemTapped(index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              isSelected
                  ? Icon(icon, color: Colors.white, size: 22)
                  : ShaderMask(
                      shaderCallback: (bounds) =>
                          gradient.createShader(bounds),
                      child: Icon(icon, color: Colors.white, size: 22),
                    ),
              const SizedBox(height: 3),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: isSelected
                    ? Text(
                        label,
                        maxLines: 1,
                        softWrap: false,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      )
                    : ShaderMask(
                        shaderCallback: (bounds) =>
                            gradient.createShader(bounds),
                        child: Text(
                          label,
                          maxLines: 1,
                          softWrap: false,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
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

  // Highlighted Premium Nav Item for FlashFit
  Widget _buildHighlightedNavItem({required int index}) {
    final bool isSelected = _selectedIndex == index;

    return Expanded(
      flex: 5,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _onItemTapped(index),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 200),
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 4),
                decoration: BoxDecoration(
                  gradient: isSelected
                      ? const LinearGradient(
                          colors: [
                            Color(0xFF00E5FF),
                            Color(0xFF6366F1),
                          ],
                        )
                      : LinearGradient(
                          colors: [
                            const Color(0xFF00E5FF).withOpacity(0.18),
                            const Color(0xFF6366F1).withOpacity(0.18),
                          ],
                        ),
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(
                    color: isSelected
                        ? Colors.transparent
                        : const Color(0xFF00E5FF).withOpacity(0.6),
                    width: 1.2,
                  ),
                  boxShadow: isSelected
                      ? [
                          BoxShadow(
                            color: const Color(0xFF00E5FF).withOpacity(0.4),
                            blurRadius: 8,
                            spreadRadius: 1,
                          ),
                        ]
                      : null,
                ),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.bolt_rounded,
                        size: 15,
                        color: isSelected ? Colors.black : const Color(0xFF00E5FF),
                      ),
                      const SizedBox(width: 2),
                      Text(
                        'FlashFit',
                        maxLines: 1,
                        softWrap: false,
                        style: TextStyle(
                          color: isSelected ? Colors.black : Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 0.2,
                        ),
                      ),
                    ],
                  ),
                ),
                child,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

// ─── Glass bar + sliding selection pill + tabs ────────────────────────────────
class _GlassNavBar extends StatelessWidget {
  final List<_NavItem> items;
  final int selectedIndex;
  final List<Animation<double>> bounceAnimations;
  final Animation<double> pulseAnimation;
  final ValueChanged<int> onTap;

  const _GlassNavBar({
    required this.items,
    required this.selectedIndex,
    required this.bounceAnimations,
    required this.pulseAnimation,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return _LiquidGlassPill(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final itemWidth = constraints.maxWidth / items.length;
          return Stack(
            clipBehavior: Clip.none,
            children: [
              _SlidingPill(
                selectedIndex: selectedIndex,
                itemWidth: itemWidth,
                barHeight: _kNavH,
              ),
              const SizedBox(height: 2),
              Container(
                width: 4,
                height: 4,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: isSelected
                      ? const Color(0xFF00E5FF)
                      : Colors.transparent,
                ),
              ),
            ],
          ),
          border: Border.all(
            color: Colors.white.withValues(alpha: isHome ? 0.34 : 0.26),
            width: 1.0,
          ),
          boxShadow: [
            BoxShadow(
              color: Colors.white.withValues(alpha: isHome ? 0.16 : 0.09),
              blurRadius: isHome ? 14 : 10,
              blurStyle: BlurStyle.outer,
            ),
          ],
        ),
      ),
    );
  }
}

// ─── Individual tab (no per-tab background, no blue hover pop) ───────────────
class _NavTab extends StatelessWidget {
  final _NavItem item;
  final bool isActive;
  final double width;
  final Animation<double> bounce;
  final Animation<double> pulse;
  final VoidCallback onTap;

  const _NavTab({
    required this.item,
    required this.isActive,
    required this.width,
    required this.bounce,
    required this.pulse,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      body: _pages[_selectedIndex],
      bottomNavigationBar: Container(
        decoration: BoxDecoration(
          color: const Color(0xFF0A0A10),
          border: Border(
            top: BorderSide(
              color: Colors.white.withOpacity(0.08),
              width: 0.8,
            ),
          ),
        ),
        child: SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: const BoxConstraints(minHeight: 60),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 2),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  _buildNavItem(
                    icon: Icons.home,
                    label: "Home",
                    index: 0,
                  ),
                  _buildNavItem(
                    icon: Icons.queue_play_next_sharp,
                    label: "AI Plan",
                    index: 1,
                  ),
                  _buildHighlightedNavItem(
                    index: 2,
                  ),
                  _buildNavItem(
                    icon: Icons.calculate,
                    label: "Calculator",
                    index: 3,
                  ),
                  _buildNavItem(
                    icon: Icons.badge_outlined,
                    label: "Profile",
                    index: 4,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
