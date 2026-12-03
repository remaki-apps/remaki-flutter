import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:google_fonts/google_fonts.dart';
import '../providers/app_provider.dart';
import '../services/api_service.dart';
import '../models/models.dart';
import '../widgets/tenant_avatar.dart';
import '../widgets/app_shimmer.dart';
import '../widgets/fancy_toast.dart';
import '../widgets/payment_splitup_card.dart';
// import '../providers/notification_provider.dart';
// import '../widgets/in_app_notification_center.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> {
  int _pendingApprovalsCount = 0;
  int _pendingComplaintsCount = 0;
  // ignore: unused_field
  double _monthlyPlatformFeeCollected = 0.0;
  // ignore: unused_field
  int _platformFeeTenantsCount = 0;
  // ignore: unused_field
  double _platformFeePerTenant = 5.0;
  bool _isLoadingApprovals = false;
  bool _isPaymentHistoryExpanded = false;
  final Set<String> _expandedPaymentIds = {};

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      if (!ApiService.isLoggedIn) {
        context.go('/login');
        return;
      }
      final appProvider = Provider.of<AppProvider>(context, listen: false);
      final bool hasExistingData = appProvider.rooms.isNotEmpty || appProvider.tenants.isNotEmpty;
      await appProvider.loadFromAPI(showLoading: !hasExistingData);
      if (!ApiService.isLoggedIn && mounted) {
        context.go('/login');
        return;
      }
      _loadPendingApprovals();
      _loadPendingComplaints();
      _loadPlatformFeeSummary();
    });
  }

  void _refreshDashboardForSelectedProperty() {
    _loadPendingApprovals();
    _loadPendingComplaints();
    _loadPlatformFeeSummary();
  }

  Future<void> _loadPlatformFeeSummary() async {
    try {
      final appProvider = Provider.of<AppProvider>(context, listen: false);
      final propId = appProvider.selectedPropertyId;
      final data = await ApiService.fetchPropertyPlatformFeeSummary(propertyId: propId);
      if (mounted) {
        setState(() {
          _monthlyPlatformFeeCollected = (data['monthlyPlatformFeeCollected'] as num?)?.toDouble() ?? 0.0;
          _platformFeeTenantsCount = (data['totalTenantsContributed'] as num?)?.toInt() ?? 0;
          _platformFeePerTenant = (data['feePerTenant'] as num?)?.toDouble() ?? 5.0;
        });
      }
    } catch (_) {}
  }

  Future<void> _loadPendingComplaints() async {
    try {
      final propId = context.read<AppProvider>().effectivePropertyId;
      final count = await ApiService.fetchPendingComplaintsCount(propertyId: propId);
      if (mounted) {
        setState(() {
          _pendingComplaintsCount = count;
        });
      }
    } catch (_) {}
  }

  Future<void> _loadPendingApprovals() async {
    if (_isLoadingApprovals) return;
    _isLoadingApprovals = true;
    try {
      final appProvider = Provider.of<AppProvider>(context, listen: false);
      final propId = (appProvider.selectedPropertyId != null && appProvider.selectedPropertyId != 'ALL')
          ? appProvider.selectedPropertyId
          : null;
      final count = await ApiService.fetchPendingApprovalsCount(propertyId: propId);
      if (mounted) {
        setState(() {
          _pendingApprovalsCount = count;
        });
      }
    } catch (_) {
      // Gracefully ignore if offline or error
    } finally {
      if (mounted) {
        setState(() {
          _isLoadingApprovals = false;
        });
      }
    }
  }

  Future<void> _handleRefresh() async {
    final appProvider = Provider.of<AppProvider>(context, listen: false);
    await Future.wait([
      appProvider.loadFromAPI(),
      _loadPendingApprovals(),
      _loadPendingComplaints(),
      _loadPlatformFeeSummary(),
    ]);
    if (mounted && appProvider.lastSyncError != null) {
      FancyToast.showError(
        context,
        'Sync Failed',
        message: appProvider.lastSyncError!,
      );
    }
  }

  String _getGreeting() {
    final hour = DateTime.now().hour;
    if (hour < 12) return 'Good Morning';
    if (hour < 17) return 'Good Afternoon';
    return 'Good Evening';
  }

  String _formatPaymentDate(DateTime date) {
    final local = date.toLocal();
    if (local.hour == 0 && local.minute == 0 && local.second == 0) {
      return DateFormat('dd MMM yyyy').format(local);
    }
    return DateFormat('dd MMM, hh:mm a').format(local);
  }

  String _formatCurrency(num amount) {
    return NumberFormat('#,##,###').format(amount);
  }

  // Light botanical sage-cream glassmorphic palette with PG doodles
  static const Color _bgDeep = Color(0xFFEEF5EF);
  static const Color _bgMid = Color(0xFFE0ECE2);
  static const Color _bgBottom = Color(0xFFE9F2EA);
  static const Color _sageLight = Color(0xFF2D5A43);
  static const Color _sageMid = Color(0xFF4A7C59);
  static const Color _textPrimary = Color(0xFF12261C);
  static const Color _textSecondary = Color(0xFF557061);
  static const Color _mintPositive = Color(0xFF15803D);
  static const Color _amberWarn = Color(0xFFD97706);
  static const Color _roseDanger = Color(0xFFDC2626);

  BoxDecoration _glassCardDecoration({double radius = 20, double alpha = 0.78}) {
    return BoxDecoration(
      color: Colors.white.withValues(alpha: alpha),
      borderRadius: BorderRadius.circular(radius),
      border: Border.all(
        color: _sageLight.withValues(alpha: 0.14),
        width: 1,
      ),
      boxShadow: [
        BoxShadow(
          color: const Color(0xFF142D20).withValues(alpha: 0.06),
          blurRadius: 16,
          offset: const Offset(0, 5),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final appProvider = Provider.of<AppProvider>(context);
    final monthYear = DateFormat('MMMM yyyy').format(DateTime.now());

    final expectedRent = appProvider.expectedRentOnly;
    final collectedRent = appProvider.collectedRentOnly;
    final pendingRent = appProvider.pendingRentOnly;
    final bool isDataLoading = appProvider.isLoading ||
        (appProvider.pgName.isEmpty && appProvider.rooms.isEmpty && appProvider.lastSyncError == null);

    return Scaffold(
      backgroundColor: _bgDeep,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [_bgDeep, _bgMid, _bgBottom],
          ),
        ),
        child: Stack(
          children: [
            // Subtle ambient botanical glow orbs + PG concept doodles
            Positioned.fill(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _RemakiDoodlePainter(
                    color: _sageLight.withValues(alpha: 0.075),
                  ),
                ),
              ),
            ),
            Positioned(
              top: -80,
              right: -60,
              child: Container(
                width: 240,
                height: 240,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      const Color(0xFF86B895).withValues(alpha: 0.22),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            Positioned(
              bottom: 120,
              left: -80,
              child: Container(
                width: 220,
                height: 220,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      const Color(0xFF9AB882).withValues(alpha: 0.20),
                      Colors.transparent,
                    ],
                  ),
                ),
              ),
            ),
            SafeArea(
              child: RefreshIndicator(
                onRefresh: _handleRefresh,
                color: _sageLight,
                backgroundColor: Colors.white,
                child: isDataLoading
                    ? const DashboardSkeleton()
                    : Scrollbar(
                        child: SingleChildScrollView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          padding: EdgeInsets.fromLTRB(16.0, 12.0, 16.0, 120.0 + MediaQuery.paddingOf(context).bottom),
                          child: Center(
                            child: ConstrainedBox(
                              constraints: const BoxConstraints(maxWidth: 960),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // 1. Sleek PG & Owner Identity Banner
                                  _buildPGIdentityCard(context, appProvider),
                                  const SizedBox(height: 16),

                                  // 2. Modern Quick Actions Hub (Add Tenant, Notice, Unpaid Rent, Approvals)
                                  _buildQuickActionsSection(context, appProvider),
                                  const SizedBox(height: 16),

                                  // 3. Bed Occupancy & Capacity Bento Card
                                  _buildOccupancyCard(context, appProvider),
                                  const SizedBox(height: 16),

                                  // 4. Rent Collection Overview Card
                                  _buildRentOverviewCard(
                                    context: context,
                                    monthYear: monthYear,
                                    expectedRent: expectedRent,
                                    collectedRent: collectedRent,
                                    pendingRent: pendingRent,
                                    unpaidCount: appProvider.unpaidTenants.length,
                                  ),
                                  const SizedBox(height: 16),

                                  // 5. Payment History (Month-wise Transactions & Summary)
                                  _buildPaymentHistorySection(
                                    context: context,
                                    appProvider: appProvider,
                                    payments: appProvider.currentPayments,
                                  ),
                                  const SizedBox(height: 24),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPGIdentityCard(BuildContext context, AppProvider appProvider) {
    final greeting = _getGreeting();
    final ownerName = appProvider.adminName.isNotEmpty ? appProvider.adminName : 'Owner';
    final pgName = appProvider.pgName.isNotEmpty
        ? appProvider.pgName
        : (appProvider.properties.isNotEmpty ? appProvider.properties.first.name : '');
    final pgAddress = appProvider.pgAddress;
    final canSwitchProperty = appProvider.properties.length > 1;

    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          width: double.infinity,
          decoration: _glassCardDecoration(radius: 20, alpha: 0.82),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              onTap: canSwitchProperty ? () => _showPropertySelectorModal(context, appProvider) : null,
              borderRadius: BorderRadius.circular(20),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 15),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Container(
                      width: 44,
                      height: 44,
                      decoration: BoxDecoration(
                        color: _sageLight,
                        borderRadius: BorderRadius.circular(13),
                      ),
                      child: const Icon(
                        Icons.apartment_rounded,
                        color: Colors.white,
                        size: 21,
                      ),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            children: [
                              Flexible(
                                child: Text(
                                  '$greeting, $ownerName',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: GoogleFonts.lato(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                    color: _textSecondary,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 4),
                              const Text('👋', style: TextStyle(fontSize: 10)),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                                decoration: BoxDecoration(
                                  color: _mintPositive.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: _mintPositive.withValues(alpha: 0.35),
                                    width: 1,
                                  ),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 5,
                                      height: 5,
                                      decoration: const BoxDecoration(
                                        color: _mintPositive,
                                        shape: BoxShape.circle,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    const Text(
                                      'Active',
                                      style: TextStyle(
                                        fontSize: 9,
                                        fontWeight: FontWeight.w700,
                                        color: _mintPositive,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          Text(
                            pgName,
                            style: GoogleFonts.playfairDisplay(
                              fontSize: 19,
                              fontWeight: FontWeight.w700,
                              letterSpacing: -0.2,
                              color: _textPrimary,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                          if (pgAddress.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Row(
                              children: [
                                Icon(
                                  Icons.location_on_rounded,
                                  size: 11,
                                  color: _sageMid.withValues(alpha: 0.9),
                                ),
                                const SizedBox(width: 3),
                                Expanded(
                                  child: Text(
                                    pgAddress,
                                    style: const TextStyle(
                                      fontSize: 11,
                                      color: _textSecondary,
                                      fontWeight: FontWeight.w500,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (canSwitchProperty) ...[
                      const SizedBox(width: 8),
                      Material(
                        color: Colors.transparent,
                        child: InkWell(
                          onTap: () => _showPropertySelectorModal(context, appProvider),
                          borderRadius: BorderRadius.circular(12),
                          child: Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.08),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(
                                color: Colors.white.withValues(alpha: 0.16),
                                width: 1,
                              ),
                            ),
                            child: const Icon(
                              Icons.keyboard_arrow_down_rounded,
                              size: 22,
                              color: _sageLight,
                            ),
                          ),
                        ),
                      ),
                    ],
                // Notification Bell Button with live unread badge (Commented out notification flow)
                /*
                const SizedBox(width: 8),
                Consumer<NotificationProvider>(
                  builder: (context, notifProvider, _) {
                    final unread = notifProvider.unreadCount;
                    return GestureDetector(
                      onTap: () => InAppNotificationCenter.show(context),
                      behavior: HitTestBehavior.opaque,
                      child: Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: unread > 0 ? const Color(0xFFEEF2FF) : const Color(0xFFF8FAFC),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: unread > 0 ? const Color(0xFFC7D2FE) : const Color(0xFFE2E8F0),
                            width: 1.2,
                          ),
                        ),
                        child: Stack(
                          clipBehavior: Clip.none,
                          children: [
                            Center(
                              child: Icon(
                                unread > 0 ? Icons.notifications_active_rounded : Icons.notifications_none_rounded,
                                color: unread > 0 ? const Color(0xFF4F46E5) : const Color(0xFF64748B),
                                size: 22,
                              ),
                            ),
                            if (unread > 0)
                              Positioned(
                                top: -3,
                                right: -3,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1.5),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFEF4444),
                                    borderRadius: BorderRadius.circular(10),
                                    border: Border.all(color: Colors.white, width: 1.5),
                                  ),
                                  child: Text(
                                    unread > 9 ? '9+' : '$unread',
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 9,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
                */
              ],
            ),
          ),
        ),
      ),
    ),
      ),
    );
  }

  void _showPropertySelectorModal(BuildContext context, AppProvider appProvider) async {
    appProvider.setNavBarHidden(true);
    await showModalBottomSheet(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (context) {
        return BackdropFilter(
          filter: ImageFilter.blur(sigmaX: 16, sigmaY: 16),
          child: Container(
            padding: EdgeInsets.fromLTRB(20, 12, 20, 24 + MediaQuery.paddingOf(context).bottom),
            decoration: BoxDecoration(
              color: _bgMid.withValues(alpha: 0.94),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(24)),
              border: Border.all(color: Colors.white.withValues(alpha: 0.16), width: 1.5),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.4),
                  blurRadius: 24,
                  offset: const Offset(0, -6),
                ),
              ],
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(8),
                          decoration: BoxDecoration(
                            gradient: const LinearGradient(
                              colors: [_sageLight, _sageMid],
                            ),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: const Icon(
                            Icons.apartment_rounded,
                            color: _bgDeep,
                            size: 18,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          'Switch Property',
                          style: GoogleFonts.playfairDisplay(
                            fontSize: 18,
                            fontWeight: FontWeight.w700,
                            color: _textPrimary,
                          ),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                        borderRadius: BorderRadius.circular(20),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.16), width: 1),
                      ),
                      child: Text(
                        '${appProvider.properties.length} Properties',
                        style: GoogleFonts.lato(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: _sageLight,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Flexible(
                  child: SingleChildScrollView(
                    child: Column(
                      children: [
                        ...appProvider.properties.map((prop) {
                          final isSelected = prop.id == appProvider.selectedPropertyId;
                          return Padding(
                            padding: const EdgeInsets.only(bottom: 10),
                            child: InkWell(
                              onTap: () {
                                appProvider.selectProperty(prop.id);
                                Navigator.pop(context);
                                _refreshDashboardForSelectedProperty();
                              },
                              borderRadius: BorderRadius.circular(14),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 200),
                                padding: const EdgeInsets.all(14),
                                decoration: BoxDecoration(
                                  gradient: isSelected
                                      ? const LinearGradient(colors: [_sageLight, _sageMid])
                                      : null,
                                  color: isSelected ? null : Colors.white.withValues(alpha: 0.06),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: isSelected ? _sageLight : Colors.white.withValues(alpha: 0.14),
                                    width: 1.2,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 42,
                                      height: 42,
                                      decoration: BoxDecoration(
                                        color: isSelected
                                            ? _bgDeep.withValues(alpha: 0.14)
                                            : Colors.white.withValues(alpha: 0.08),
                                        borderRadius: BorderRadius.circular(12),
                                      ),
                                      child: Icon(
                                        Icons.business_rounded,
                                        color: isSelected ? _bgDeep : _sageLight,
                                        size: 20,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            prop.name,
                                            style: GoogleFonts.lato(
                                              fontSize: 14,
                                              fontWeight: FontWeight.w700,
                                              color: isSelected ? _bgDeep : _textPrimary,
                                            ),
                                          ),
                                          if (prop.city.isNotEmpty || prop.address.isNotEmpty) ...[
                                            const SizedBox(height: 2),
                                            Text(
                                              prop.city.isNotEmpty ? prop.city : prop.address,
                                              style: GoogleFonts.lato(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w500,
                                                color: isSelected
                                                    ? _bgDeep.withValues(alpha: 0.78)
                                                    : _textSecondary,
                                              ),
                                              maxLines: 1,
                                              overflow: TextOverflow.ellipsis,
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    if (isSelected)
                                      Container(
                                        padding: const EdgeInsets.all(4),
                                        decoration: const BoxDecoration(
                                          color: _bgDeep,
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(
                                          Icons.check_rounded,
                                          size: 14,
                                          color: _sageLight,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        }),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
    appProvider.setNavBarHidden(false);
  }

  Widget _buildQuickActionsSection(BuildContext context, AppProvider appProvider) {
    final unpaidCount = appProvider.unpaidTenants.length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              'QUICK ACTIONS',
              style: GoogleFonts.lato(
                fontSize: 11,
                fontWeight: FontWeight.w800,
                color: _textSecondary,
                letterSpacing: 1.1,
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Wrap(
                spacing: 6,
                runSpacing: 4,
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (unpaidCount > 0)
                    GestureDetector(
                      onTap: () => context.push('/unpaid_tenants'),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                        decoration: BoxDecoration(
                          color: const Color(0xFFFDEAEA),
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: const Color(0xFFF3B8B8), width: 1),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.06),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 7,
                              height: 7,
                              decoration: const BoxDecoration(
                                color: Color(0xFFDC2626),
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '$unpaidCount Unpaid',
                              style: GoogleFonts.lato(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: const Color(0xFFDC2626),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (_pendingApprovalsCount > 0)
                    GestureDetector(
                      onTap: () async {
                        await context.push('/approvals');
                        _loadPendingApprovals();
                      },
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: _amberWarn.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: _amberWarn.withValues(alpha: 0.35)),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 5,
                              height: 5,
                              decoration: const BoxDecoration(
                                color: _amberWarn,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 5),
                            Text(
                              '$_pendingApprovalsCount Approvals',
                              style: const TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: _amberWarn,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        // Row 1: Complaints, Approvals, Unpaid Dues
        Row(
          children: [
            _buildQuickActionButton(
              label: 'Complaints',
              icon: Icons.assignment_late_outlined,
              bgColor: _amberWarn.withValues(alpha: 0.16),
              iconColor: _amberWarn,
              badgeCount: _pendingComplaintsCount,
              onTap: () async {
                await context.push('/admin_complaints');
                _loadPendingComplaints();
              },
            ),
            const SizedBox(width: 12),
            _buildQuickActionButton(
              label: 'Approvals',
              icon: Icons.fact_check_outlined,
              bgColor: _mintPositive.withValues(alpha: 0.16),
              iconColor: _mintPositive,
              badgeCount: _pendingApprovalsCount,
              onTap: () async {
                await context.push('/approvals');
                _loadPendingApprovals();
              },
            ),
            const SizedBox(width: 12),
            _buildQuickActionButton(
              label: 'Unpaid Dues',
              icon: Icons.pending_actions_rounded,
              bgColor: _roseDanger.withValues(alpha: 0.16),
              iconColor: _roseDanger,
              badgeCount: appProvider.unpaidTenants.length,
              onTap: () => context.push('/unpaid_tenants'),
            ),
          ],
        ),
        const SizedBox(height: 12),
        // Row 2: Platform Fee, Add Tenant, Notice
        Row(
          children: [
            _buildQuickActionButton(
              label: 'Platform Fee',
              icon: Icons.receipt_long_rounded,
              bgColor: _sageLight.withValues(alpha: 0.16),
              iconColor: _sageLight,
              onTap: () async {
                await context.push('/platform_fee_summary');
                _loadPlatformFeeSummary();
              },
            ),
            const SizedBox(width: 12),
            _buildQuickActionButton(
              label: 'Add Tenant',
              icon: Icons.person_add_alt_1_rounded,
              bgColor: _sageMid.withValues(alpha: 0.2),
              iconColor: _sageLight,
              isHighlighted: true,
              onTap: () => context.push('/add_tenant'),
            ),
            const SizedBox(width: 12),
            _buildQuickActionButton(
              label: 'Notice',
              icon: Icons.campaign_rounded,
              bgColor: _amberWarn.withValues(alpha: 0.16),
              iconColor: _amberWarn,
              onTap: () => context.push('/announcements'),
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildQuickActionButton({
    required String label,
    required IconData icon,
    required Color bgColor,
    required Color iconColor,
    int? badgeCount,
    String? subLabel,
    Color? subLabelColor,
    bool isHighlighted = false,
    required VoidCallback onTap,
  }) {
    final Color effectiveIconColor = isHighlighted ? Colors.white : iconColor;
    final Color effectiveTextColor = isHighlighted ? Colors.white : _textPrimary;
    final bool hasAlert = badgeCount != null && badgeCount > 0;

    return Expanded(
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Container(
            width: double.infinity,
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: isHighlighted
                    ? const [Color(0xFF126B44), Color(0xFF074228)]
                    : const [Color(0xFFFCFBF8), Color(0xFFF3EFE8)],
              ),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(
                color: isHighlighted
                    ? const Color(0xFF28845A).withValues(alpha: 0.45)
                    : Colors.white,
                width: 1.4,
              ),
              boxShadow: [
                if (!isHighlighted)
                  BoxShadow(
                    color: Colors.white.withValues(alpha: 0.9),
                    blurRadius: 8,
                    spreadRadius: 0,
                    offset: const Offset(-3, -3),
                  ),
                BoxShadow(
                  color: const Color(0xFF142D20).withValues(alpha: isHighlighted ? 0.36 : 0.17),
                  blurRadius: 16,
                  spreadRadius: -2,
                  offset: const Offset(2, 8),
                ),
                BoxShadow(
                  color: const Color(0xFF142D20).withValues(alpha: isHighlighted ? 0.22 : 0.08),
                  blurRadius: 4,
                  spreadRadius: 0,
                  offset: const Offset(0, 2),
                ),
              ],
            ),
            child: Material(
              color: Colors.transparent,
              child: InkWell(
                onTap: onTap,
                borderRadius: BorderRadius.circular(18),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 11, horizontal: 8),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(icon, color: effectiveIconColor, size: 22),
                      const SizedBox(height: 6),
                      FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          label,
                          style: GoogleFonts.lato(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: effectiveTextColor,
                            letterSpacing: -0.1,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          textAlign: TextAlign.center,
                        ),
                      ),
                      if (subLabel != null) ...[
                        const SizedBox(height: 3),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                          decoration: BoxDecoration(
                            color: (subLabelColor ?? _sageLight).withValues(alpha: 0.14),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            subLabel,
                            style: GoogleFonts.lato(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: subLabelColor ?? _sageLight,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
          if (hasAlert)
            Positioned(
              top: -5,
              right: -4,
              child: IgnorePointer(
                child: Container(
                  width: 22,
                  height: 22,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: const Color(0xFFEF4444),
                    shape: BoxShape.circle,
                    border: Border.all(color: Colors.white, width: 1.5),
                    boxShadow: [
                      BoxShadow(
                        color: const Color(0xFFEF4444).withValues(alpha: 0.4),
                        blurRadius: 6,
                        offset: const Offset(0, 2),
                      ),
                    ],
                  ),
                  child: Text(
                    '$badgeCount',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildOccupancyCard(BuildContext context, AppProvider appProvider) {
    final occupancyPct = (appProvider.occupancyRate.clamp(0.0, 1.0) * 100).toStringAsFixed(0);

    return ClipRRect(
      borderRadius: BorderRadius.circular(22),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: _glassCardDecoration(radius: 22, alpha: 0.84),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: _sageLight,
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: const Icon(Icons.bed_rounded, size: 18, color: Colors.white),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Bed Occupancy',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.playfairDisplay(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                  color: _textPrimary,
                                ),
                              ),
                              const SizedBox(height: 1),
                              Text(
                                '${appProvider.occupiedBeds} of ${appProvider.totalBeds} beds filled',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: GoogleFonts.lato(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w600,
                                  color: _textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
                    decoration: BoxDecoration(
                      color: _sageLight.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(16),
                      border: Border.all(color: _sageLight.withValues(alpha: 0.25)),
                    ),
                    child: Text(
                      '$occupancyPct% Occupied',
                      style: GoogleFonts.lato(
                        color: _sageLight,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                children: [
                  _buildOccupancyStat(
                    title: 'Total Beds',
                    value: '${appProvider.totalBeds}',
                    color: _textPrimary,
                    icon: Icons.hotel_rounded,
                    iconColor: _textSecondary,
                    bgColor: _sageLight.withValues(alpha: 0.05),
                    borderColor: _sageLight.withValues(alpha: 0.12),
                  ),
                  const SizedBox(width: 8),
                  _buildOccupancyStat(
                    title: 'Occupied',
                    value: '${appProvider.occupiedBeds}',
                    color: _sageLight,
                    icon: Icons.person_rounded,
                    iconColor: _sageLight,
                    bgColor: _sageMid.withValues(alpha: 0.12),
                    borderColor: _sageLight.withValues(alpha: 0.24),
                  ),
                  const SizedBox(width: 8),
                  _buildOccupancyStat(
                    title: 'Available',
                    value: '${appProvider.availableBeds}',
                    color: _mintPositive,
                    icon: Icons.check_circle_outline_rounded,
                    iconColor: _mintPositive,
                    bgColor: const Color(0xFFE7F6EC),
                    borderColor: _mintPositive.withValues(alpha: 0.35),
                    onTap: () => context.push('/available_beds'),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOccupancyStat({
    required String title,
    required String value,
    required Color color,
    required IconData icon,
    required Color iconColor,
    required Color bgColor,
    required Color borderColor,
    VoidCallback? onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 10),
          decoration: BoxDecoration(
            color: bgColor,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: borderColor, width: onTap != null ? 1.4 : 1),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Container(
                    padding: const EdgeInsets.all(4),
                    decoration: BoxDecoration(
                      color: iconColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(7),
                    ),
                    child: Icon(icon, size: 13, color: iconColor),
                  ),
                  if (onTap != null)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: _mintPositive,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            'View',
                            style: TextStyle(fontSize: 9.5, fontWeight: FontWeight.w800, color: Colors.white),
                          ),
                          SizedBox(width: 2),
                          Icon(
                            Icons.arrow_forward_rounded,
                            size: 10,
                            color: Colors.white,
                          ),
                        ],
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  value,
                  style: GoogleFonts.lato(
                    fontSize: 21,
                    fontWeight: FontWeight.w900,
                    letterSpacing: -0.5,
                    color: color,
                  ),
                ),
              ),
              const SizedBox(height: 2),
              Text(
                title,
                style: GoogleFonts.lato(
                  fontSize: 10.5,
                  color: _textSecondary,
                  fontWeight: FontWeight.w700,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildRentOverviewCard({
    required BuildContext context,
    required String monthYear,
    required double expectedRent,
    required double collectedRent,
    required double pendingRent,
    required int unpaidCount,
  }) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: _glassCardDecoration(radius: 20, alpha: 0.84),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Row(
                      children: [
                        Container(
                          width: 36,
                          height: 36,
                          decoration: BoxDecoration(
                            color: _sageLight.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(11),
                          ),
                          child: const Icon(
                            Icons.account_balance_wallet_rounded,
                            size: 18,
                            color: _sageLight,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Flexible(
                          child: Text(
                            'Rent Overview',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: GoogleFonts.playfairDisplay(
                              fontSize: 18,
                              fontWeight: FontWeight.w700,
                              color: _textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      onTap: () => context.go('/rent'),
                      borderRadius: BorderRadius.circular(20),
                      child: Container(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                        decoration: BoxDecoration(
                          color: _sageLight,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.calendar_today_rounded,
                              size: 11,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 5),
                            Text(
                              monthYear,
                              style: GoogleFonts.lato(
                                color: Colors.white,
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(width: 4),
                            const Icon(Icons.arrow_forward_rounded, size: 13, color: Colors.white),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
                decoration: BoxDecoration(
                  color: _sageLight.withValues(alpha: 0.05),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: _sageLight.withValues(alpha: 0.12)),
                ),
                child: Row(
                  children: [
                    _buildRentStatColumn(
                      title: 'Expected Total',
                      value: '₹${_formatCurrency(expectedRent)}',
                      color: _textPrimary,
                      icon: Icons.receipt_outlined,
                      iconBg: _sageLight.withValues(alpha: 0.1),
                      iconColor: _textSecondary,
                    ),
                    Container(width: 1, height: 38, color: _sageLight.withValues(alpha: 0.12)),
                    _buildRentStatColumn(
                      title: 'Collected',
                      value: '₹${_formatCurrency(collectedRent)}',
                      color: _mintPositive,
                      icon: Icons.check_circle_rounded,
                      iconBg: _mintPositive.withValues(alpha: 0.14),
                      iconColor: _mintPositive,
                    ),
                    Container(width: 1, height: 38, color: _sageLight.withValues(alpha: 0.12)),
                    _buildRentStatColumn(
                      title: 'Pending',
                      value: '₹${_formatCurrency(pendingRent)}',
                      color: _roseDanger,
                      icon: Icons.schedule_rounded,
                      iconBg: _roseDanger.withValues(alpha: 0.14),
                      iconColor: _roseDanger,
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

  Widget _buildRentStatColumn({
    required String title,
    required String value,
    required Color color,
    required IconData icon,
    required Color iconBg,
    required Color iconColor,
  }) {
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(3),
                  decoration: BoxDecoration(
                    color: iconBg,
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Icon(icon, size: 12, color: iconColor),
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    title,
                    style: GoogleFonts.lato(
                      fontSize: 10.5,
                      color: _textSecondary,
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
            FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text(
                value,
                style: GoogleFonts.lato(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  letterSpacing: -0.3,
                  color: color,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildPaymentHistorySection({
    required BuildContext context,
    required AppProvider appProvider,
    required List<Payment> payments,
  }) {
    final now = DateTime.now();
    final targetMonthKey = DateFormat('yyyy-MM').format(now);
    final currentMonthStr = DateFormat('MMMM yyyy').format(now);

    final currentMonthPayments = payments.where((p) {
      if (p.billingMonth != null && p.billingMonth!.isNotEmpty) {
        return p.billingMonth == targetMonthKey;
      }
      return p.date.year == now.year && p.date.month == now.month;
    }).toList();
    currentMonthPayments.sort((a, b) => b.date.compareTo(a.date));

    final displayList = _isPaymentHistoryExpanded
        ? currentMonthPayments
        : currentMonthPayments.take(3).toList();

    return ClipRRect(
      borderRadius: BorderRadius.circular(20),
      child: BackdropFilter(
        filter: ImageFilter.blur(sigmaX: 12, sigmaY: 12),
        child: Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16),
          decoration: _glassCardDecoration(radius: 20, alpha: 0.84),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // 1. Header with Title, Count Badge, and "View All" Link
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Row(
                  children: [
                    Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: _sageMid.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: _sageLight.withValues(alpha: 0.25)),
                      ),
                      child: const Icon(
                        Icons.receipt_long_rounded,
                        size: 17,
                        color: _sageLight,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Flexible(
                      child: Text(
                        'Payment History',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: GoogleFonts.playfairDisplay(
                          fontSize: 17,
                          fontWeight: FontWeight.w700,
                          color: _textPrimary,
                        ),
                      ),
                    ),
                    if (currentMonthPayments.isNotEmpty) ...[
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                        decoration: BoxDecoration(
                          color: Colors.white.withValues(alpha: 0.1),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(color: Colors.white.withValues(alpha: 0.16), width: 1),
                        ),
                        child: Text(
                          '${currentMonthPayments.length}',
                          style: GoogleFonts.lato(
                            fontSize: 10,
                            fontWeight: FontWeight.w800,
                            color: _sageLight,
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: () => context.push('/payment_history'),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      'View All',
                      style: GoogleFonts.lato(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w700,
                        color: _sageLight,
                      ),
                    ),
                    const SizedBox(width: 3),
                    const Icon(
                      Icons.arrow_forward_rounded,
                      size: 14,
                      color: _sageLight,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),

          // 2. Transactions List or Current Month Empty State
          if (currentMonthPayments.isEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(vertical: 24, horizontal: 16),
              decoration: BoxDecoration(
                color: _sageLight.withValues(alpha: 0.04),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: _sageLight.withValues(alpha: 0.12)),
              ),
              child: Column(
                children: [
                  Image.asset(
                    'assets/images/no_payment_history.png',
                    height: 100,
                    fit: BoxFit.contain,
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'No transactions in $currentMonthStr',
                    style: GoogleFonts.lato(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: _textPrimary,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    'Payments recorded this month will appear here.',
                    style: GoogleFonts.lato(
                      fontSize: 11,
                      color: _textSecondary,
                    ),
                    textAlign: TextAlign.center,
                  ),
                ],
              ),
            )
          else ...[
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: displayList.length,
              separatorBuilder: (_, __) => Padding(
                padding: const EdgeInsets.symmetric(vertical: 8.0),
                child: Divider(height: 1, color: Colors.white.withValues(alpha: 0.08)),
              ),
              itemBuilder: (context, index) {
                final payment = displayList[index];
                return _buildPaymentRow(payment, appProvider);
              },
            ),

            // "Show More" / "Show Less" Expandable Button
            if (currentMonthPayments.length > 3) ...[
              const SizedBox(height: 12),
              GestureDetector(
                onTap: () {
                  setState(() {
                    _isPaymentHistoryExpanded = !_isPaymentHistoryExpanded;
                  });
                },
                child: Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(vertical: 10),
                  decoration: BoxDecoration(
                    color: _sageMid.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: _sageLight.withValues(alpha: 0.3), width: 1),
                  ),
                  alignment: Alignment.center,
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Text(
                        _isPaymentHistoryExpanded
                            ? 'Show Summary'
                            : 'Show More (${currentMonthPayments.length - 3} more)',
                        style: GoogleFonts.lato(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: _sageLight,
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        _isPaymentHistoryExpanded ? Icons.keyboard_arrow_up_rounded : Icons.keyboard_arrow_down_rounded,
                        size: 18,
                        color: _sageLight,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ],
        ],
      ),
    ),
      ),
    );
  }

  Widget _buildPaymentRow(Payment payment, AppProvider appProvider) {
    final paidDateStr = _formatPaymentDate(payment.date);
    final isUPI = payment.method.toUpperCase().contains('UPI');
    final isCash = payment.method.toUpperCase().contains('CASH');

    // Find matched tenant for avatar photo
    final tenant = appProvider.tenants
        .where((t) => t.id == payment.tenantId)
        .firstOrNull;

    // Resolve room and bed details
    final room = tenant != null
        ? appProvider.rooms.where((r) => r.id == tenant.roomId).firstOrNull
        : null;
    final bed = (room != null && tenant != null)
        ? room.beds.where((b) => b.id == tenant.bedId).firstOrNull
        : null;
    final roomStr = (payment.roomNumber != null && payment.roomNumber!.isNotEmpty)
        ? formatRoomName(payment.roomNumber)
        : (room != null ? formatRoomName(room.number) : '');
    final bedStr = bed != null && bed.name.isNotEmpty
        ? (bed.name.toLowerCase().startsWith('bed') ? bed.name : 'Bed ${bed.name}')
        : '';
    final roomBedInfo = [
      if (roomStr.isNotEmpty) roomStr,
      if (bedStr.isNotEmpty) bedStr,
    ].join(' • ');

    final isExpanded = _expandedPaymentIds.contains(payment.id);

    return InkWell(
      onTap: () {
        setState(() {
          if (isExpanded) {
            _expandedPaymentIds.remove(payment.id);
          } else {
            _expandedPaymentIds.add(payment.id);
          }
        });
      },
      borderRadius: BorderRadius.circular(12),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Column(
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                // Tenant Profile Avatar with clean border
                GestureDetector(
                  onTap: () {
                    if (payment.tenantId.isNotEmpty) {
                      context.push('/tenant_profile/${payment.tenantId}');
                    }
                  },
                  child: Container(
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(color: _sageLight.withValues(alpha: 0.4), width: 1.5),
                    ),
                    child: TenantAvatar(
                      name: payment.tenantName ?? tenant?.name ?? 'Tenant',
                      imageUrl: tenant?.imageUrl,
                      radius: 19,
                      enablePreview: true,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        payment.tenantName ?? tenant?.name ?? 'Tenant',
                        style: GoogleFonts.lato(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w700,
                          color: _textPrimary,
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          const Icon(
                            Icons.meeting_room_outlined,
                            size: 11.5,
                            color: _textSecondary,
                          ),
                          const SizedBox(width: 4),
                          Expanded(
                            child: Text(
                              roomBedInfo.isNotEmpty ? roomBedInfo : 'PG Tenant',
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: _textSecondary,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Text(
                      '₹${_formatCurrency(payment.calculateTotalPaid(tenant))}',
                      style: GoogleFonts.lato(
                        fontSize: 14.5,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.3,
                        color: _textPrimary,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: isUPI
                                ? _sageLight.withValues(alpha: 0.14)
                                : (isCash ? _amberWarn.withValues(alpha: 0.14) : Colors.white.withValues(alpha: 0.1)),
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(
                              color: isUPI
                                  ? _sageLight.withValues(alpha: 0.35)
                                  : (isCash ? _amberWarn.withValues(alpha: 0.35) : Colors.white.withValues(alpha: 0.2)),
                              width: 0.8,
                            ),
                          ),
                          child: Text(
                            payment.method.toUpperCase(),
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.3,
                              color: isUPI
                                  ? _sageLight
                                  : (isCash ? _amberWarn : _textSecondary),
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Container(
                          padding: const EdgeInsets.symmetric(horizontal: 5.5, vertical: 2),
                          decoration: BoxDecoration(
                            color: _mintPositive.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(5),
                            border: Border.all(color: _mintPositive.withValues(alpha: 0.35), width: 0.6),
                          ),
                          child: const Text(
                            'PAID',
                            style: TextStyle(
                              fontSize: 9,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.3,
                              color: _mintPositive,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                const SizedBox(width: 6),
                AnimatedRotation(
                  turns: isExpanded ? 0.25 : 0.0,
                  duration: const Duration(milliseconds: 200),
                  child: const Icon(
                    Icons.chevron_right_rounded,
                    size: 20,
                    color: _textSecondary,
                  ),
                ),
              ],
            ),
            if (isExpanded)
              Container(
                margin: const EdgeInsets.only(top: 8),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.94),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: PaymentSplitupCard(
                  paymentAmount: payment.amount,
                  rentAmount: payment.rentAmount,
                  platformFee: payment.platformFee,
                  bills: tenant?.additionalCharges,
                  method: payment.method,
                  notes: payment.notes,
                  paymentDate: payment.date,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

/// Subtle repeating line-art doodles representing Remaki PG & Rent concepts
/// (houses, beds, keys, coins, receipts, calendars).
class _RemakiDoodlePainter extends CustomPainter {
  final Color color;

  const _RemakiDoodlePainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    const double cellW = 110;
    const double cellH = 110;
    final int cols = (size.width / cellW).ceil() + 1;
    final int rows = (size.height / cellH).ceil() + 1;

    for (int r = 0; r < rows; r++) {
      for (int c = 0; c < cols; c++) {
        final double cx = c * cellW + (r.isOdd ? cellW * 0.45 : 28);
        final double cy = r * cellH + 34;
        final int kind = (r * 3 + c) % 5;

        canvas.save();
        canvas.translate(cx, cy);
        canvas.rotate(((r + c) % 3 - 1) * 0.18);

        switch (kind) {
          case 0:
            _drawHouseDoodle(canvas, paint);
            break;
          case 1:
            _drawBedDoodle(canvas, paint);
            break;
          case 2:
            _drawKeyDoodle(canvas, paint);
            break;
          case 3:
            _drawCoinDoodle(canvas, paint);
            break;
          case 4:
            _drawReceiptDoodle(canvas, paint);
            break;
        }
        canvas.restore();
      }
    }
  }

  void _drawHouseDoodle(Canvas canvas, Paint paint) {
    final roof = Path()
      ..moveTo(-14, 0)
      ..lineTo(0, -12)
      ..lineTo(14, 0);
    canvas.drawPath(roof, paint);
    canvas.drawRect(const Rect.fromLTWH(-10, 0, 20, 14), paint);
    canvas.drawRect(const Rect.fromLTWH(-3, 6, 6, 8), paint);
  }

  void _drawBedDoodle(Canvas canvas, Paint paint) {
    // Bed frame + headboard + pillow
    canvas.drawLine(const Offset(-14, 8), const Offset(-14, -8), paint);
    canvas.drawLine(const Offset(-14, 4), const Offset(14, 4), paint);
    canvas.drawLine(const Offset(14, 8), const Offset(14, 0), paint);
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(-11, -3, 7, 5), const Radius.circular(2)),
      paint,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(const Rect.fromLTWH(-2, -1, 14, 5), const Radius.circular(2)),
      paint,
    );
  }

  void _drawKeyDoodle(Canvas canvas, Paint paint) {
    canvas.drawCircle(const Offset(-7, 0), 6, paint);
    canvas.drawLine(const Offset(-1, 0), const Offset(14, 0), paint);
    canvas.drawLine(const Offset(9, 0), const Offset(9, 5), paint);
    canvas.drawLine(const Offset(13, 0), const Offset(13, 4), paint);
  }

  void _drawCoinDoodle(Canvas canvas, Paint paint) {
    canvas.drawCircle(Offset.zero, 11, paint);
    // Rupee symbol ₹
    canvas.drawLine(const Offset(-4, -4), const Offset(4, -4), paint);
    canvas.drawLine(const Offset(-4, -1), const Offset(4, -1), paint);
    final curve = Path()
      ..moveTo(-1, -4)
      ..quadraticBezierTo(4, -1, -3, 2)
      ..lineTo(3, 6);
    canvas.drawPath(curve, paint);
  }

  void _drawReceiptDoodle(Canvas canvas, Paint paint) {
    final path = Path()
      ..moveTo(-9, -12)
      ..lineTo(9, -12)
      ..lineTo(9, 11)
      ..lineTo(5, 8)
      ..lineTo(0, 11)
      ..lineTo(-5, 8)
      ..lineTo(-9, 11)
      ..close();
    canvas.drawPath(path, paint);
    canvas.drawLine(const Offset(-5, -6), const Offset(5, -6), paint);
    canvas.drawLine(const Offset(-5, -1), const Offset(5, -1), paint);
    canvas.drawLine(const Offset(-5, 4), const Offset(2, 4), paint);
  }

  @override
  bool shouldRepaint(covariant _RemakiDoodlePainter oldDelegate) => oldDelegate.color != color;
}
