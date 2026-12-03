import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:google_fonts/google_fonts.dart';
import 'package:provider/provider.dart';
import '../providers/app_provider.dart';

class MainShell extends StatelessWidget {
  final Widget child;
  const MainShell({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final int selectedIndex = _calculateSelectedIndex(context);
    final appProvider = Provider.of<AppProvider>(context);
    final bool isNavBarHidden = appProvider.isNavBarHidden;
    final bool isKeyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final bool hideDock = isNavBarHidden || isKeyboardOpen;

    return Scaffold(
      resizeToAvoidBottomInset: true,
      body: Stack(
        children: [
          // 1. Full height page content extending behind floating nav bar
          Positioned.fill(
            child: child,
          ),

          // 2. Translucent Frosted Glass Floating Navigation Bar Dock (Hides smoothly when keyboard or dropdown opens)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: IgnorePointer(
              ignoring: hideDock,
              child: AnimatedSlide(
                offset: hideDock ? const Offset(0, 2) : Offset.zero,
                duration: const Duration(milliseconds: 250),
                curve: Curves.easeInOut,
                child: AnimatedOpacity(
                  opacity: hideDock ? 0.0 : 1.0,
                  duration: const Duration(milliseconds: 200),
                  child: SafeArea(
                  maintainBottomViewPadding: true,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 580),
                      child: Container(
                        margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: const Color(0xFF2D5A43).withValues(alpha: 0.14),
                            width: 1.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: const Color(0xFF142D20).withValues(alpha: 0.10),
                              blurRadius: 24,
                              spreadRadius: 0,
                              offset: const Offset(0, 8),
                            ),
                          ],
                        ),
                        child: ClipRRect(
                          borderRadius: BorderRadius.circular(24),
                          child: BackdropFilter(
                            filter: ImageFilter.blur(sigmaX: 18, sigmaY: 18),
                            child: Container(
                              height: 66,
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                              color: Colors.white.withValues(alpha: 0.84),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                                children: [
                                  _buildNavItem(context, 0, Icons.dashboard_rounded, Icons.dashboard_outlined, 'Dashboard', selectedIndex == 0),
                                  _buildNavItem(context, 1, Icons.bed_rounded, Icons.bed_outlined, 'Rooms', selectedIndex == 1),
                                  _buildNavItem(context, 2, Icons.people_rounded, Icons.people_outline_rounded, 'Tenants', selectedIndex == 2),
                                  _buildNavItem(context, 3, Icons.account_balance_wallet_rounded, Icons.account_balance_wallet_outlined, 'Payments', selectedIndex == 3),
                                  _buildNavItem(context, 4, Icons.grid_view_rounded, Icons.grid_view_outlined, 'More', selectedIndex == 4),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNavItem(BuildContext context, int index, IconData activeIcon, IconData inactiveIcon, String label, bool isSelected) {
    return Expanded(
      child: GestureDetector(
        onTap: () => _onItemTapped(index, context),
        behavior: HitTestBehavior.opaque,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOutCubic,
          padding: const EdgeInsets.symmetric(vertical: 5),
          decoration: BoxDecoration(
            color: isSelected
                ? const Color(0xFF2D5A43).withValues(alpha: 0.13)
                : Colors.transparent,
            borderRadius: BorderRadius.circular(16),
            border: isSelected
                ? Border.all(
                    color: const Color(0xFF2D5A43).withValues(alpha: 0.25),
                    width: 1,
                  )
                : null,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                isSelected ? activeIcon : inactiveIcon,
                color: isSelected ? const Color(0xFF1E4431) : const Color(0xFF647D6E),
                size: 20,
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: GoogleFonts.lato(
                  fontSize: 10.5,
                  fontWeight: isSelected ? FontWeight.w800 : FontWeight.w600,
                  color: isSelected ? const Color(0xFF1E4431) : const Color(0xFF647D6E),
                  letterSpacing: -0.2,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static int _calculateSelectedIndex(BuildContext context) {
    final String location = GoRouterState.of(context).uri.path;
    if (location.startsWith('/rooms')) {
      return 1;
    }
    if (location.startsWith('/tenants')) {
      return 2;
    }
    if (location.startsWith('/rent')) {
      return 3;
    }
    if (location.startsWith('/more')) {
      return 4;
    }
    return 0; // Default home
  }

  void _onItemTapped(int index, BuildContext context) {
    switch (index) {
      case 0:
        GoRouter.of(context).go('/');
        break;
      case 1:
        GoRouter.of(context).go('/rooms');
        break;
      case 2:
        GoRouter.of(context).go('/tenants');
        break;
      case 3:
        GoRouter.of(context).go('/rent');
        break;
      case 4:
        GoRouter.of(context).go('/more');
        break;
    }
  }
}
