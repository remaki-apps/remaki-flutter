import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:go_router/go_router.dart';
import 'package:fl_chart/fl_chart.dart';
import 'package:intl/intl.dart';
import 'package:google_fonts/google_fonts.dart';
import '../providers/app_provider.dart';
import '../theme/app_theme.dart';
import '../models/models.dart';
import '../widgets/app_shimmer.dart';

class RentScreen extends StatefulWidget {
  const RentScreen({super.key});

  @override
  State<RentScreen> createState() => _RentScreenState();
}

class _RentScreenState extends State<RentScreen> {
  bool _showBills = false;
  DateTime _selectedMonth = DateTime(
    DateTime.now().year,
    DateTime.now().month,
    1,
  );

  DateTime get _currentMonth =>
      DateTime(DateTime.now().year, DateTime.now().month, 1);

  DateTime _getEarliestPaymentMonth(List<Payment> payments) {
    if (payments.isEmpty) return _currentMonth;
    DateTime earliest = payments.first.date;
    for (final p in payments) {
      if (p.date.isBefore(earliest)) {
        earliest = p.date;
      }
    }
    return DateTime(earliest.year, earliest.month, 1);
  }

  void _prevMonth(DateTime earliestMonth) {
    final prev = DateTime(_selectedMonth.year, _selectedMonth.month - 1, 1);
    if (!prev.isBefore(earliestMonth)) {
      setState(() {
        _selectedMonth = prev;
      });
    }
  }

  void _nextMonth() {
    final next = DateTime(_selectedMonth.year, _selectedMonth.month + 1, 1);
    if (!next.isAfter(_currentMonth)) {
      setState(() {
        _selectedMonth = next;
      });
    }
  }

  void _resetToCurrentMonth() {
    setState(() {
      _selectedMonth = _currentMonth;
    });
  }

  @override
  Widget build(BuildContext context) {
    final appProvider = Provider.of<AppProvider>(context);
    final earliestMonth = _getEarliestPaymentMonth(appProvider.currentPayments);
    final bool canGoPrev = _selectedMonth.isAfter(earliestMonth);
    final bool canGoNext = _selectedMonth.isBefore(_currentMonth);
    final bool isCurrentMonth =
        _selectedMonth.year == _currentMonth.year &&
        _selectedMonth.month == _currentMonth.month;
    final selectedMonthStr = DateFormat('MMMM yyyy').format(_selectedMonth);
    final targetMonthKey = DateFormat('yyyy-MM').format(_selectedMonth);
    final tenantMap = {for (final t in appProvider.currentTenants) t.id: t};

    // Filter payments for the selected month
    final monthPayments = appProvider.currentPayments.where((p) {
      if (p.billingMonth != null && p.billingMonth!.isNotEmpty) {
        return p.billingMonth == targetMonthKey;
      }
      return p.date.year == _selectedMonth.year &&
          p.date.month == _selectedMonth.month;
    }).toList();

    bool isBillPayment(Payment p) {
      if (p.billAmount > 0) return true;
      final t = tenantMap[p.tenantId];
      final tenantRent = t?.rentAmount ?? 0.0;
      final effectiveRent = (p.rentAmount > 0 && p.rentAmount < p.amount)
          ? p.rentAmount
          : (tenantRent > 0 && tenantRent < (p.amount - p.platformFee)
                ? tenantRent
                : (p.rentAmount > 0 ? p.rentAmount : p.amount));
      final billPortion = p.amount - effectiveRent - p.platformFee;
      if (billPortion > 0.01) return true;
      final notesLower = (p.notes ?? '').toLowerCase();
      final hasExplicitBillKeyword =
          notesLower.contains('bill') ||
          notesLower.contains('utility') ||
          notesLower.contains('electric') ||
          notesLower.contains('current') ||
          notesLower.contains('water') ||
          notesLower.contains('wifi') ||
          notesLower.contains('eb') ||
          notesLower.contains('clean') ||
          notesLower.contains('maintenance') ||
          notesLower.contains('mess') ||
          notesLower.contains('food') ||
          notesLower.contains('split');
      if (hasExplicitBillKeyword) return true;
      if (p.rentAmount <= 0 && !notesLower.contains('rent')) return true;
      return false;
    }

    bool isRentPayment(Payment p) {
      if (p.rentAmount > 0) return true;
      final notesLower = (p.notes ?? '').toLowerCase();
      if (notesLower.contains('rent')) return true;
      return !isBillPayment(p);
    }

    final monthRentPayments = monthPayments.where(isRentPayment).toList();
    final monthBillPayments = monthPayments.where(isBillPayment).toList();

    // Filter charges for the selected month
    final allMonthCharges = <Map<String, dynamic>>[];
    for (final tenant in appProvider.currentTenants) {
      for (final charge in tenant.additionalCharges) {
        if (charge.billType == 'RENT') continue;
        final chargeDate = charge.billDueDate ?? charge.date;
        if (chargeDate.year == _selectedMonth.year &&
            chargeDate.month == _selectedMonth.month) {
          allMonthCharges.add({'charge': charge, 'tenant': tenant});
        }
      }
    }

    // Compute Metrics for Selected Month
    final double expectedAmount;
    final double collectedAmount;
    final double pendingAmount;
    final int paidCount;
    final int unpaidCount;

    double fullPaidAmount = 0.0;
    double partialPaidAmount = 0.0;
    double partialRemainingAmount = 0.0;
    int partialCount = 0;
    List<Tenant> fullyPaidTenants = [];
    List<Tenant> partiallyPaidTenants = [];

    int upcomingCount = 0;
    if (!_showBills) {
      if (isCurrentMonth) {
        expectedAmount = appProvider.expectedRentOnly;
        collectedAmount = appProvider.collectedRentOnly;
        pendingAmount = appProvider.pendingRentOnly;
        fullyPaidTenants = appProvider.currentTenants
            .where((t) => (t.isPaid || t.paymentStatus == 'PAID') && t.rentAmount > 0)
            .toList();
        partiallyPaidTenants = appProvider.currentTenants
            .where((t) => !t.isPaid && t.paymentStatus != 'PAID' && t.isPartiallyPaid && t.rentAmount > 0)
            .toList();
        fullPaidAmount = fullyPaidTenants.fold(
          0.0,
          (sum, t) => sum + math.max(0.0, math.max(t.rentAmount, t.pendingRentAmount) - t.pendingRentAmount),
        );
        partialPaidAmount = partiallyPaidTenants.fold(
          0.0,
          (sum, t) => sum + math.max(0.0, t.rentAmount - t.pendingRentAmount),
        );
        partialRemainingAmount = partiallyPaidTenants.fold(
          0.0,
          (sum, t) => sum + t.pendingRentAmount,
        );
        paidCount = fullyPaidTenants.length;
        partialCount = partiallyPaidTenants.length;
        unpaidCount = appProvider.currentTenants.where((t) => !t.isPaid && t.paymentStatus != 'PAID' && t.rentAmount > 0).length;
        upcomingCount = appProvider.currentTenants.where((t) => (!t.isPaid && t.paymentStatus != 'PAID' && t.rentAmount > 0) && t.isUpcoming).length;
      } else {
        final rentExpectedRaw = appProvider.currentTenants.fold(0.0, (sum, t) {
          if (t.moveInDate.isAfter(
            DateTime(_selectedMonth.year, _selectedMonth.month + 1, 1),
          ))
            return sum;
          return sum + t.rentAmount;
        });
        collectedAmount = monthRentPayments.fold(0.0, (sum, p) {
          final t = tenantMap[p.tenantId];
          double rAmt = p.rentAmount;
          double bAmt = p.billAmount;
          final nLower = (p.notes ?? '').toLowerCase();
          if (nLower.contains('&') && bAmt <= 0) {
            final charges = t?.additionalCharges ?? [];
            final matched = charges.firstWhere(
              (c) =>
                  c.description.trim().isNotEmpty &&
                  c.description.toLowerCase().trim() != 'bill' &&
                  nLower.contains(c.description.toLowerCase().trim()),
              orElse: () => AdditionalCharge(
                id: '',
                description: '',
                amount: 0,
                date: DateTime.now(),
                billType: '',
                status: '',
              ),
            );
            if (matched.amount > 0 &&
                matched.amount < (p.amount - p.platformFee)) {
              bAmt = matched.amount;
              rAmt = math.max(0.0, p.amount - p.platformFee - bAmt);
            }
          }
          if (rAmt <= 0) {
            rAmt = math.max(0.0, p.amount - p.platformFee - bAmt);
          }
          return sum + rAmt;
        });
        expectedAmount = math.max(rentExpectedRaw, collectedAmount);
        pendingAmount = math.max(0.0, expectedAmount - collectedAmount);
        paidCount = monthRentPayments.map((p) => p.tenantId).toSet().length;
        fullPaidAmount = collectedAmount;
        fullyPaidTenants = appProvider.currentTenants
            .where((t) => monthRentPayments.any((p) => p.tenantId == t.id))
            .toList();
        unpaidCount = math.max(
          0,
          appProvider.currentTenants.length - paidCount,
        );
      }
    } else {
      if (isCurrentMonth) {
        expectedAmount = appProvider.expectedBillsOnly;
        collectedAmount = appProvider.collectedBillsOnly;
        pendingAmount = appProvider.pendingBillsOnly;
        fullyPaidTenants = appProvider.currentTenants
            .where((t) => t.totalPendingBills == 0 && t.additionalCharges.any((c) => c.billType != 'RENT'))
            .toList();
        partiallyPaidTenants = appProvider.currentTenants
            .where((t) => t.totalPendingBills > 0 && t.totalPaidBills > 0)
            .toList();
        fullPaidAmount = fullyPaidTenants.fold(0.0, (sum, t) => sum + t.totalPaidBills);
        partialPaidAmount = partiallyPaidTenants.fold(0.0, (sum, t) => sum + t.totalPaidBills);
        partialRemainingAmount = partiallyPaidTenants.fold(0.0, (sum, t) => sum + t.totalPendingBills);
        paidCount = fullyPaidTenants.length;
        partialCount = partiallyPaidTenants.length;
        unpaidCount = appProvider.currentTenants.where((t) => t.totalPendingBills > 0).length;
      } else {
        final billsExpectedFromCharges = allMonthCharges.fold(
          0.0,
          (sum, item) => sum + (item['charge'] as AdditionalCharge).amount,
        );
        final billsCollectedFromPayments = monthBillPayments.fold(0.0, (
          sum,
          p,
        ) {
          final t = tenantMap[p.tenantId];
          double bAmt = p.billAmount;
          final nLower = (p.notes ?? '').toLowerCase();
          if (nLower.contains('&') && bAmt <= 0) {
            final charges = t?.additionalCharges ?? [];
            final matched = charges.firstWhere(
              (c) =>
                  c.description.trim().isNotEmpty &&
                  c.description.toLowerCase().trim() != 'bill' &&
                  nLower.contains(c.description.toLowerCase().trim()),
              orElse: () => AdditionalCharge(
                id: '',
                description: '',
                amount: 0,
                date: DateTime.now(),
                billType: '',
                status: '',
              ),
            );
            if (matched.amount > 0 &&
                matched.amount < (p.amount - p.platformFee)) {
              bAmt = matched.amount;
            }
          }
          return sum + bAmt;
        });
        final billsCollectedFromCharges = allMonthCharges
            .where(
              (item) => (item['charge'] as AdditionalCharge).status == 'PAID',
            )
            .fold(
              0.0,
              (sum, item) => sum + (item['charge'] as AdditionalCharge).amount,
            );
        collectedAmount = math.max(
          billsCollectedFromPayments,
          billsCollectedFromCharges,
        );
        expectedAmount = math.max(billsExpectedFromCharges, collectedAmount);
        pendingAmount = math.max(0.0, expectedAmount - collectedAmount);
        paidCount = allMonthCharges.where((item) => (item['charge'] as AdditionalCharge).status == 'PAID').map((item) => (item['tenant'] as Tenant).id).toSet().length;
        fullPaidAmount = collectedAmount;
        fullyPaidTenants = allMonthCharges
            .where((item) => (item['charge'] as AdditionalCharge).status == 'PAID')
            .map((item) => item['tenant'] as Tenant)
            .toSet()
            .toList();
        unpaidCount = allMonthCharges.where((item) {
          final s = (item['charge'] as AdditionalCharge).status;
          return s == 'PENDING' || s == 'UNPAID';
        }).map((item) => (item['tenant'] as Tenant).id).toSet().length;
      }
    }

    final double rawRate = expectedAmount > 0
        ? (collectedAmount / expectedAmount) * 100
        : 0.0;
    // If there are pending dues, never let the collection rate display or round to 100%
    final double collectionRate = (pendingAmount > 0 && rawRate >= 99.9)
        ? 99.9
        : rawRate.clamp(0.0, 100.0);

    final String collectionRateText;
    if (expectedAmount <= 0) {
      collectionRateText = '0% Collected';
    } else if (pendingAmount <= 0 && collectedAmount >= expectedAmount) {
      collectionRateText = '100% Collected';
    } else if (pendingAmount > 0 && rawRate >= 99.9) {
      collectionRateText = '99.9% Collected';
    } else {
      final formatted = collectionRate.toStringAsFixed(1);
      collectionRateText =
          '${formatted.endsWith('.0') ? collectionRate.toInt() : formatted}% Collected';
    }

    return Scaffold(
      backgroundColor: const Color(0xFFF8F9FD),
      appBar: AppBar(
        backgroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        title: Column(
          children: [
            Text(
              _showBills ? 'Bills Overview' : 'Rent Overview',
              style: GoogleFonts.lato(
                fontSize: 18,
                fontWeight: FontWeight.w700,
                color: const Color(0xFF0F172A),
              ),
            ),
            const SizedBox(height: 2),
            Text(
              selectedMonthStr,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: Color(0xFF64748B),
              ),
            ),
          ],
        ),
        centerTitle: true,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(color: const Color(0xFFE2E8F0), height: 1),
        ),
      ),
      body: RefreshIndicator(
        onRefresh: () => appProvider.loadFromAPI(),
        color: AppTheme.primaryColor,
        child: appProvider.isLoading
            ? const RentOverviewSkeleton()
            : Scrollbar(
                child: SingleChildScrollView(
                  physics: const AlwaysScrollableScrollPhysics(),
                  padding: EdgeInsets.fromLTRB(
                    16,
                    14,
                    16,
                    120 + MediaQuery.paddingOf(context).bottom,
                  ),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 960),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          // 1. Classic Segmented Switcher (Rent vs Bills)
                          Container(
                            padding: const EdgeInsets.all(4),
                            decoration: BoxDecoration(
                              color: const Color(0xFFE2E8F0),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              children: [
                                _buildSegmentButton(
                                  title: 'Monthly Rent',
                                  icon: Icons.home_rounded,
                                  isSelected: !_showBills,
                                  onTap: () {
                                    if (_showBills)
                                      setState(() => _showBills = false);
                                  },
                                ),
                                _buildSegmentButton(
                                  title: 'Utility Bills',
                                  icon: Icons.bolt_rounded,
                                  isSelected: _showBills,
                                  onTap: () {
                                    if (!_showBills)
                                      setState(() => _showBills = true);
                                  },
                                ),
                              ],
                            ),
                          ),
                          const SizedBox(height: 12),

                          // 1.5. Month-Wise Payment History Navigation Bar
                          _buildMonthNavigationBar(
                            selectedMonthStr: selectedMonthStr,
                            isCurrentMonth: isCurrentMonth,
                            canGoPrev: canGoPrev,
                            canGoNext: canGoNext,
                            onPrev: () => _prevMonth(earliestMonth),
                            onNext: _nextMonth,
                          ),
                          const SizedBox(height: 16),

                          AnimatedSwitcher(
                            duration: const Duration(milliseconds: 240),
                            switchInCurve: Curves.easeOutCubic,
                            switchOutCurve: Curves.easeInCubic,
                            transitionBuilder:
                                (Widget child, Animation<double> animation) {
                                  return FadeTransition(
                                    opacity: animation,
                                    child: child,
                                  );
                                },
                            child: KeyedSubtree(
                              key: ValueKey<bool>(_showBills),
                              child: Column(
                                children: [
                                  // 2. Three Metric Cards (Expected, Collected, Pending)
                                  Row(
                                    children: [
                                      _buildMetricCard(
                                        title: 'Expected',
                                        amount: expectedAmount,
                                        color: AppTheme.primaryColor,
                                        bgColor: const Color(0xFFEEF2FF),
                                        icon: Icons
                                            .account_balance_wallet_outlined,
                                      ),
                                      const SizedBox(width: 8),
                                      _buildMetricCard(
                                        title: 'Collected',
                                        amount: collectedAmount,
                                        color: const Color(0xFF16A34A),
                                        bgColor: const Color(0xFFF0FDF4),
                                        icon:
                                            Icons.check_circle_outline_rounded,
                                      ),
                                      const SizedBox(width: 8),
                                      _buildMetricCard(
                                        title: 'Pending',
                                        amount: pendingAmount,
                                        color: AppTheme.danger,
                                        bgColor: const Color(0xFFFEF2F2),
                                        icon: Icons.pending_actions_rounded,
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 16),

                                  // 3. Collection Progress & Donut Chart Card
                                  Container(
                                    padding: const EdgeInsets.all(18),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: const Color(0xFFE2E8F0),
                                      ),
                                      boxShadow: const [
                                        BoxShadow(
                                          color: Color(0x04000000),
                                          blurRadius: 6,
                                          offset: Offset(0, 2),
                                        ),
                                      ],
                                    ),
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.spaceBetween,
                                          children: [
                                            Text(
                                              'COLLECTION PERFORMANCE',
                                              style: GoogleFonts.lato(
                                                fontSize: 11,
                                                fontWeight: FontWeight.w700,
                                                color: const Color(0xFF64748B),
                                                letterSpacing: 0.5,
                                              ),
                                            ),
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 8,
                                                    vertical: 3,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: collectionRate >= 80
                                                    ? const Color(0xFFDCFCE7)
                                                    : (collectionRate >= 50
                                                          ? const Color(
                                                              0xFFFEF3C7,
                                                            )
                                                          : const Color(
                                                              0xFFFEE2E2,
                                                            )),
                                                borderRadius:
                                                    BorderRadius.circular(6),
                                              ),
                                              child: Text(
                                                collectionRateText,
                                                style: TextStyle(
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.bold,
                                                  color: collectionRate >= 80
                                                      ? const Color(0xFF15803D)
                                                      : (collectionRate >= 50
                                                            ? const Color(
                                                                0xFFB45309,
                                                              )
                                                            : const Color(
                                                                0xFFB91C1C,
                                                              )),
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 10),

                                        // Linear Progress Bar
                                        ClipRRect(
                                          borderRadius: BorderRadius.circular(
                                            6,
                                          ),
                                          child: LinearProgressIndicator(
                                            value: expectedAmount > 0
                                                ? (pendingAmount > 0
                                                      ? (collectedAmount /
                                                                expectedAmount)
                                                            .clamp(0.0, 0.96)
                                                      : (collectedAmount /
                                                                expectedAmount)
                                                            .clamp(0.0, 1.0))
                                                : 0.0,
                                            minHeight: 8,
                                            backgroundColor: pendingAmount > 0
                                                ? const Color(0xFFFEE2E2)
                                                : const Color(0xFFF1F5F9),
                                            valueColor:
                                                const AlwaysStoppedAnimation<
                                                  Color
                                                >(Color(0xFF16A34A)),
                                          ),
                                        ),
                                        const SizedBox(height: 20),

                                        // Donut Pie Chart
                                        SizedBox(
                                          height: 180,
                                          child: Stack(
                                            alignment: Alignment.center,
                                            children: [
                                              Builder(
                                                builder: (context) {
                                                  final hasCollected =
                                                      collectedAmount > 0;
                                                  final hasPending =
                                                      pendingAmount > 0;
                                                  final List<
                                                    PieChartSectionData
                                                  >
                                                  chartSections;

                                                  if (hasCollected &&
                                                      hasPending) {
                                                    final total =
                                                        collectedAmount +
                                                        pendingAmount;
                                                    // Guarantee a minimum visual ratio of 6% (~21.6 degrees) for any non-zero slice
                                                    // so neither sliver collapses or gets erased by section spacing in fl_chart
                                                    const minRatio = 0.06;
                                                    final minVal =
                                                        total * minRatio;

                                                    double visualCollected =
                                                        collectedAmount;
                                                    double visualPending =
                                                        pendingAmount;

                                                    if (visualPending <
                                                        minVal) {
                                                      visualPending = minVal;
                                                      visualCollected =
                                                          total - minVal;
                                                    } else if (visualCollected <
                                                        minVal) {
                                                      visualCollected = minVal;
                                                      visualPending =
                                                          total - minVal;
                                                    }

                                                    chartSections = [
                                                      PieChartSectionData(
                                                        color: const Color(
                                                          0xFF16A34A,
                                                        ),
                                                        value: visualCollected,
                                                        title: '',
                                                        radius: 22,
                                                      ),
                                                      PieChartSectionData(
                                                        color: AppTheme.danger,
                                                        value: visualPending,
                                                        title: '',
                                                        radius: 22,
                                                      ),
                                                    ];
                                                  } else if (hasCollected) {
                                                    chartSections = [
                                                      PieChartSectionData(
                                                        color: const Color(
                                                          0xFF16A34A,
                                                        ),
                                                        value: collectedAmount,
                                                        title: '',
                                                        radius: 22,
                                                      ),
                                                    ];
                                                  } else if (hasPending) {
                                                    chartSections = [
                                                      PieChartSectionData(
                                                        color: AppTheme.danger,
                                                        value: pendingAmount,
                                                        title: '',
                                                        radius: 22,
                                                      ),
                                                    ];
                                                  } else {
                                                    chartSections = [
                                                      PieChartSectionData(
                                                        color: const Color(
                                                          0xFFE2E8F0,
                                                        ),
                                                        value: 1,
                                                        title: '',
                                                        radius: 18,
                                                      ),
                                                    ];
                                                  }

                                                  return PieChart(
                                                    PieChartData(
                                                      sectionsSpace:
                                                          (hasCollected &&
                                                              hasPending)
                                                          ? 3
                                                          : 0,
                                                      centerSpaceRadius: 55,
                                                      startDegreeOffset: -90,
                                                      sections: chartSections,
                                                    ),
                                                  );
                                                },
                                              ),
                                              Column(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Text(
                                                    _showBills
                                                        ? 'Total Bills'
                                                        : 'Total Rent',
                                                    style: const TextStyle(
                                                      fontSize: 11,
                                                      color: Color(0xFF64748B),
                                                      fontWeight:
                                                          FontWeight.w500,
                                                    ),
                                                  ),
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    '₹${expectedAmount.toStringAsFixed(0)}',
                                                    style: GoogleFonts.lato(
                                                      fontSize: 18,
                                                      fontWeight:
                                                          FontWeight.w800,
                                                      color: const Color(
                                                        0xFF0F172A,
                                                      ),
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ],
                                          ),
                                        ),
                                        const SizedBox(height: 14),

                                        // Chart Legend Strip
                                        Row(
                                          mainAxisAlignment:
                                              MainAxisAlignment.center,
                                          children: [
                                            _buildChartLegend(
                                              color: const Color(0xFF16A34A),
                                              label: 'Collected',
                                              amount: collectedAmount,
                                            ),
                                            const SizedBox(width: 24),
                                            _buildChartLegend(
                                              color: AppTheme.danger,
                                              label: 'Pending',
                                              amount: pendingAmount,
                                            ),
                                          ],
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 16),

                                  // 4. Breakdown Cards (Paid vs Unpaid Tenants)
                                  Container(
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(14),
                                      border: Border.all(
                                        color: const Color(0xFFE2E8F0),
                                      ),
                                      boxShadow: const [
                                        BoxShadow(
                                          color: Color(0x04000000),
                                          blurRadius: 6,
                                          offset: Offset(0, 2),
                                        ),
                                      ],
                                    ),
                                    child: Column(
                                      children: [
                                        // Fully Paid Tile
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 16,
                                            vertical: 14,
                                          ),
                                          child: Row(
                                            children: [
                                              Container(
                                                width: 36,
                                                height: 36,
                                                decoration: BoxDecoration(
                                                  color: const Color(
                                                    0xFFF0FDF4,
                                                  ),
                                                  borderRadius:
                                                      BorderRadius.circular(10),
                                                ),
                                                child: const Icon(
                                                  Icons.check_circle_rounded,
                                                  color: Color(0xFF16A34A),
                                                  size: 20,
                                                ),
                                              ),
                                              const SizedBox(width: 12),
                                              Expanded(
                                                child: Column(
                                                  crossAxisAlignment:
                                                      CrossAxisAlignment.start,
                                                  children: [
                                                    const Text(
                                                      'Fully Cleared',
                                                      style: TextStyle(
                                                        fontSize: 14,
                                                        fontWeight:
                                                            FontWeight.bold,
                                                        color: Color(
                                                          0xFF0F172A,
                                                        ),
                                                      ),
                                                    ),
                                                    const SizedBox(height: 2),
                                                    Text(
                                                      '$paidCount tenant(s) with no pending dues',
                                                      style: const TextStyle(
                                                        fontSize: 12,
                                                        color: Color(
                                                          0xFF64748B,
                                                        ),
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                              ),
                                              Text(
                                                '₹${collectedAmount.toStringAsFixed(0)}',
                                                style: const TextStyle(
                                                  fontSize: 15,
                                                  fontWeight: FontWeight.bold,
                                                  color: Color(0xFF16A34A),
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                        const Divider(
                                          height: 1,
                                          color: Color(0xFFF1F5F9),
                                        ),

                                        // Pending Dues Tile (Clickable to jump to unpaid tenants)
                                        InkWell(
                                          borderRadius: const BorderRadius.only(
                                            bottomLeft: Radius.circular(14),
                                            bottomRight: Radius.circular(14),
                                          ),
                                          onTap: () => context.push(
                                            '/unpaid_tenants?filter=${_showBills ? 'bills' : 'rent'}',
                                          ),
                                          child: Padding(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 16,
                                              vertical: 14,
                                            ),
                                            child: Row(
                                              children: [
                                                Container(
                                                  width: 36,
                                                  height: 36,
                                                  decoration: BoxDecoration(
                                                    color: const Color(
                                                      0xFFFEF2F2,
                                                    ),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          10,
                                                        ),
                                                  ),
                                                  child: const Icon(
                                                    Icons.error_outline_rounded,
                                                    color: AppTheme.danger,
                                                    size: 20,
                                                  ),
                                                ),
                                                const SizedBox(width: 12),
                                                Expanded(
                                                  child: Column(
                                                    crossAxisAlignment:
                                                        CrossAxisAlignment
                                                            .start,
                                                    children: [
                                                      const Text(
                                                        'Pending Collection',
                                                        style: TextStyle(
                                                          fontSize: 14,
                                                          fontWeight:
                                                              FontWeight.bold,
                                                          color: Color(
                                                            0xFF0F172A,
                                                          ),
                                                        ),
                                                      ),
                                                      const SizedBox(height: 2),
                                                      Text(
                                                        upcomingCount > 0
                                                            ? '$unpaidCount tenant(s) pending ($upcomingCount upcoming)'
                                                            : '$unpaidCount tenant(s) pending payment',
                                                        style: const TextStyle(
                                                          fontSize: 12,
                                                          color: Color(
                                                            0xFF64748B,
                                                          ),
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                                Row(
                                                  children: [
                                                    Text(
                                                      '₹${pendingAmount.toStringAsFixed(0)}',
                                                      style: const TextStyle(
                                                        fontSize: 15,
                                                        fontWeight:
                                                            FontWeight.bold,
                                                        color: AppTheme.danger,
                                                      ),
                                                    ),
                                                    const SizedBox(width: 4),
                                                    const Icon(
                                                      Icons
                                                          .chevron_right_rounded,
                                                      size: 18,
                                                      color: Color(0xFF94A3B8),
                                                    ),
                                                  ],
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                  const SizedBox(height: 16),

            // 4. Breakdown Cards (Paid vs Unpaid Tenants)
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: const Color(0xFFE2E8F0)),
                boxShadow: const [
                  BoxShadow(
                    color: Color(0x04000000),
                    blurRadius: 6,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
              child: Column(
                children: [
                  // Fully Paid Tile (Clickable to show fully paid tenants)
                  InkWell(
                    borderRadius: const BorderRadius.only(
                      topLeft: Radius.circular(14),
                      topRight: Radius.circular(14),
                    ),
                    onTap: () => _showTenantBreakdownSheet(
                      context,
                      appProvider,
                      title: 'Fully Cleared',
                      tenants: fullyPaidTenants,
                      isPartial: false,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: const Color(0xFFF0FDF4),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(Icons.check_circle_rounded, color: Color(0xFF16A34A), size: 20),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Fully Cleared',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF0F172A),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '$paidCount tenant(s) with no pending dues',
                                  style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                                ),
                              ],
                            ),
                          ),
                          Row(
                            children: [
                              Text(
                                '₹${fullPaidAmount.toStringAsFixed(0)}',
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFF16A34A),
                                ),
                              ),
                              const SizedBox(width: 4),
                              const Icon(Icons.chevron_right_rounded, color: Color(0xFF94A3B8), size: 20),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Divider(height: 1, color: Color(0xFFF1F5F9)),

                  // Partially Paid Tile
                  InkWell(
                    onTap: () => _showTenantBreakdownSheet(
                      context,
                      appProvider,
                      title: 'Amount Paid Partially',
                      tenants: partiallyPaidTenants,
                      isPartial: true,
                    ),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: const Color(0xFFFFFBEB),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: const Icon(Icons.pie_chart_outline_rounded, color: Color(0xFFD97706), size: 20),
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                const Text(
                                  'Amount Paid Partially',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.bold,
                                    color: Color(0xFF0F172A),
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  '$partialCount tenant(s) • ₹${partialRemainingAmount.toStringAsFixed(0)} remaining',
                                  style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                                ),
                              ],
                            ),
                          ),
                          Row(
                            children: [
                              Text(
                                '₹${partialPaidAmount.toStringAsFixed(0)}',
                                style: const TextStyle(
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                  color: Color(0xFFD97706),
                                ),
                              ),
                              const SizedBox(width: 4),
                              const Icon(Icons.chevron_right_rounded, color: Color(0xFF94A3B8), size: 20),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Divider(height: 1, color: Color(0xFFF1F5F9)),

                  // Pending Dues Tile (Clickable to jump to unpaid tenants)
                  InkWell(
                    borderRadius: const BorderRadius.only(
                      bottomLeft: Radius.circular(14),
                      bottomRight: Radius.circular(14),
                    ),
                    onTap: () => context.push('/unpaid_tenants?filter=${_showBills ? 'bills' : 'rent'}'),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            height: 36,
                            decoration: BoxDecoration(
                              color: const Color(0xFFFEF2F2),
                              borderRadius: BorderRadius.circular(10),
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
      ),
    ),
  ],
  ),
  ),
  ),
  ),
  ),
  ),
);
  }

  Widget _buildMonthNavigationBar({
    required String selectedMonthStr,
    required bool isCurrentMonth,
    required bool canGoPrev,
    required bool canGoNext,
    required VoidCallback? onPrev,
    required VoidCallback? onNext,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0), width: 1),
        boxShadow: const [
          BoxShadow(
            color: Color(0x060F172A),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          IconButton(
            icon: Icon(
              Icons.chevron_left_rounded,
              size: 22,
              color: canGoPrev
                  ? const Color(0xFF1E293B)
                  : const Color(0xFFCBD5E1),
            ),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            splashRadius: 18,
            onPressed: canGoPrev ? onPrev : null,
            tooltip: canGoPrev ? 'Previous Month' : 'First Recorded Month',
          ),
          GestureDetector(
            onTap: isCurrentMonth ? null : _resetToCurrentMonth,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.calendar_month_rounded,
                  size: 16,
                  color: AppTheme.primaryColor,
                ),
                const SizedBox(width: 6),
                Text(
                  selectedMonthStr,
                  style: GoogleFonts.lato(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: const Color(0xFF0F172A),
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2.5,
                  ),
                  decoration: BoxDecoration(
                    color: isCurrentMonth
                        ? const Color(0xFFEEF2FF)
                        : const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(6),
                    border: Border.all(
                      color: isCurrentMonth
                          ? const Color(0xFFC7D2FE)
                          : const Color(0xFFE2E8F0),
                      width: 0.6,
                    ),
                  ),
                  child: Text(
                    isCurrentMonth ? 'Current' : 'Reset',
                    style: GoogleFonts.lato(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: isCurrentMonth
                          ? const Color(0xFF4F46E5)
                          : const Color(0xFF64748B),
                    ),
                  ),
                ),
              ],
            ),
          ),
          IconButton(
            icon: Icon(
              Icons.chevron_right_rounded,
              size: 22,
              color: canGoNext
                  ? const Color(0xFF1E293B)
                  : const Color(0xFFCBD5E1),
            ),
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 36, minHeight: 36),
            splashRadius: 18,
            onPressed: canGoNext ? onNext : null,
            tooltip: canGoNext ? 'Next Month' : 'Current Month',
          ),
        ],
      ),
    );
  }

  Widget _buildMonthPaymentHistorySection({
    required String selectedMonthStr,
    required List<Payment> payments,
    required List<Map<String, dynamic>> charges,
    required bool isBillsTab,
    required AppProvider appProvider,
  }) {
    final tenantMap = {for (final t in appProvider.currentTenants) t.id: t};

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFE2E8F0)),
        boxShadow: const [
          BoxShadow(
            color: Color(0x04000000),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Section Title
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(7),
                      decoration: BoxDecoration(
                        color: const Color(0xFFEEF2FF),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: const Icon(
                        Icons.history_rounded,
                        color: AppTheme.primaryColor,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Payment History',
                          style: GoogleFonts.lato(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: const Color(0xFF0F172A),
                          ),
                        ),
                        Text(
                          selectedMonthStr,
                          style: const TextStyle(
                            fontSize: 11,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F5F9),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${payments.length} Records',
                    style: GoogleFonts.lato(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF475569),
                    ),
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: Color(0xFFF1F5F9)),

          if (payments.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 28, horizontal: 20),
              child: Center(
                child: Column(
                  children: [
                    Icon(
                      isBillsTab
                          ? Icons.receipt_long_outlined
                          : Icons.account_balance_wallet_outlined,
                      size: 38,
                      color: const Color(0xFFCBD5E1),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'No ${isBillsTab ? "bill" : "rent"} payments recorded for $selectedMonthStr',
                      style: GoogleFonts.lato(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: const Color(0xFF64748B),
                      ),
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 4),
                    const Text(
                      'Collected payments in this month will appear here',
                      style: TextStyle(fontSize: 11, color: Color(0xFF94A3B8)),
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            )
          else
            ListView.separated(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              itemCount: payments.length,
              separatorBuilder: (_, __) =>
                  const Divider(height: 1, color: Color(0xFFF1F5F9)),
              itemBuilder: (context, index) {
                final p = payments[index];
                final tenant = tenantMap[p.tenantId];
                final tenantDisplayName =
                    p.tenantName ?? tenant?.name ?? 'Tenant';
                final room = tenant != null
                    ? appProvider.rooms
                          .where((r) => r.id == tenant.roomId)
                          .firstOrNull
                    : null;
                final tenantRoomNum = room != null ? room.number : '';
                final roomInfo =
                    (p.roomNumber != null && p.roomNumber!.isNotEmpty)
                    ? formatRoomName(p.roomNumber)
                    : (tenantRoomNum.isNotEmpty
                          ? formatRoomName(tenantRoomNum)
                          : 'PG Tenant');
                final bed = (room != null && tenant != null)
                    ? room.beds.where((b) => b.id == tenant.bedId).firstOrNull
                    : null;
                final bedStr = bed != null && bed.name.isNotEmpty
                    ? (bed.name.toLowerCase().startsWith('bed')
                          ? bed.name
                          : 'Bed ${bed.name}')
                    : '';
                final roomBedInfo = [
                  if (roomInfo.isNotEmpty) roomInfo,
                  if (bedStr.isNotEmpty) bedStr,
                ].join(' • ');

                return ListTile(
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 4,
                  ),
                  leading: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: const Color(0xFFF0FDF4),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: const Icon(
                      Icons.check_circle_rounded,
                      color: Color(0xFF16A34A),
                      size: 20,
                    ),
                  ),
                  title: Text(
                    tenantDisplayName,
                    style: GoogleFonts.lato(
                      fontSize: 13.5,
                      fontWeight: FontWeight.w700,
                      color: const Color(0xFF0F172A),
                    ),
                  ),
                  subtitle: Builder(
                    builder: (context) {
                      String sub =
                          (p.notes != null && p.notes!.trim().isNotEmpty)
                          ? (roomBedInfo.isNotEmpty
                                ? '$roomBedInfo • ${p.notes!.trim()}'
                                : p.notes!.trim())
                          : (roomBedInfo.isNotEmpty
                                ? roomBedInfo
                                : 'PG Tenant');
                      if (isBillsTab && p.notes != null) {
                        final segments = p.notes!
                            .split(RegExp(r'[,&]'))
                            .map((s) => s.trim())
                            .where(
                              (s) =>
                                  s.isNotEmpty &&
                                  !s.toLowerCase().contains('rent'),
                            )
                            .toList();
                        if (segments.isNotEmpty) {
                          var billName = segments.first
                              .replaceAll(
                                RegExp(
                                  r'^(utility\s*bills?|bills?)\s*:\s*',
                                  caseSensitive: false,
                                ),
                                '',
                              )
                              .trim();
                          billName = billName
                              .replaceAll(
                                RegExp(
                                  r'^(utility\s*bills?|bills?)\s*',
                                  caseSensitive: false,
                                ),
                                '',
                              )
                              .trim();
                          if (billName.isNotEmpty) {
                            sub = roomBedInfo.isNotEmpty
                                ? '$roomBedInfo • $billName'
                                : billName;
                          }
                        }
                      } else if (!isBillsTab &&
                          p.notes != null &&
                          p.notes!.toLowerCase().contains('rent')) {
                        final segments = p.notes!
                            .split(RegExp(r'[,&]'))
                            .map((s) => s.trim())
                            .toList();
                        final rentPart = segments
                            .firstWhere(
                              (s) => s.toLowerCase().contains('rent'),
                              orElse: () => '',
                            )
                            .trim();
                        if (rentPart.isNotEmpty) {
                          sub = roomBedInfo.isNotEmpty
                              ? '$roomBedInfo • $rentPart'
                              : rentPart;
                        }
                      }
                      return Text(
                        sub,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF64748B),
                        ),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      );
                    },
                  ),
                  trailing: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      Builder(
                        builder: (context) {
                          double effectiveBill = p.billAmount;
                          double effectiveRent = p.rentAmount;

                          final notesLower = (p.notes ?? '').toLowerCase();
                          final bool isCombinedNote = notesLower.contains('&');

                          if (isCombinedNote && effectiveBill <= 0) {
                            final charges = tenant?.additionalCharges ?? [];
                            final matchedCharge = charges.firstWhere(
                              (c) {
                                final desc = c.description.toLowerCase().trim();
                                return desc.isNotEmpty &&
                                    desc != 'bill' &&
                                    desc != 'utility' &&
                                    notesLower.contains(desc);
                              },
                              orElse: () => AdditionalCharge(
                                id: '',
                                description: '',
                                amount: 0,
                                date: DateTime.now(),
                                billType: '',
                                status: '',
                              ),
                            );
                            if (matchedCharge.amount > 0 &&
                                matchedCharge.amount <
                                    (p.amount - p.platformFee)) {
                              effectiveBill = matchedCharge.amount;
                              effectiveRent = math.max(
                                0.0,
                                p.amount - p.platformFee - effectiveBill,
                              );
                            }
                          }

                          if (effectiveRent <= 0) {
                            effectiveRent = math.max(
                              0.0,
                              p.amount - p.platformFee - effectiveBill,
                            );
                          }

                          final displayAmt = isBillsTab
                              ? effectiveBill
                              : effectiveRent;
                          return Text(
                            '+₹${displayAmt.toStringAsFixed(0)}',
                            style: GoogleFonts.lato(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                              color: const Color(0xFF16A34A),
                            ),
                          );
                        },
                      ),
                      const SizedBox(height: 2),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 1.5,
                        ),
                        decoration: BoxDecoration(
                          color: const Color(0xFFF1F5F9),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          p.method.toUpperCase(),
                          style: const TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF475569),
                          ),
                        ),
                      ),
                    ],
                  ),
                  onTap: (tenant != null || p.tenantId.isNotEmpty)
                      ? () {
                          final targetId = p.tenantId.isNotEmpty
                              ? p.tenantId
                              : (tenant?.id ?? '');
                          if (targetId.isNotEmpty) {
                            context.push(
                              '/tenant_profile/$targetId',
                              extra: tenant,
                            );
                          }
                        }
                      : null,
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _buildSegmentButton({
    required String title,
    required IconData icon,
    required bool isSelected,
    required VoidCallback onTap,
  }) {
    return Expanded(
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 150),
          padding: const EdgeInsets.symmetric(vertical: 8),
          decoration: BoxDecoration(
            color: isSelected ? Colors.white : Colors.transparent,
            borderRadius: BorderRadius.circular(8),
            boxShadow: isSelected
                ? const [
                    BoxShadow(
                      color: Color(0x0A000000),
                      blurRadius: 4,
                      offset: Offset(0, 1),
                    ),
                  ]
                : null,
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                icon,
                size: 16,
                color: isSelected
                    ? AppTheme.primaryColor
                    : const Color(0xFF64748B),
              ),
              const SizedBox(width: 6),
              Text(
                title,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
                  color: isSelected
                      ? AppTheme.primaryColor
                      : const Color(0xFF64748B),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMetricCard({
    required String title,
    required double amount,
    required Color color,
    required Color bgColor,
    required IconData icon,
  }) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: const Color(0xFFE2E8F0)),
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 28,
              height: 28,
              decoration: BoxDecoration(
                color: bgColor,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Icon(icon, color: color, size: 16),
            ),
            const SizedBox(height: 8),
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                '₹${amount.toStringAsFixed(0)}',
                style: GoogleFonts.lato(
                  fontSize: 15,
                  fontWeight: FontWeight.w800,
                  color: color,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              title,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w500,
                color: Color(0xFF64748B),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildChartLegend({
    required Color color,
    required String label,
    required double amount,
  }) {
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 8,
          height: 8,
          decoration: BoxDecoration(color: color, shape: BoxShape.circle),
        ),
        const SizedBox(width: 6),
        Text(
          '$label: ',
          style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
        ),
        Text(
          '₹${amount.toStringAsFixed(0)}',
          style: const TextStyle(
            fontSize: 12,
            fontWeight: FontWeight.bold,
            color: Color(0xFF0F172A),
          ),
        ),
      ],
    );
  }

  void _showTenantBreakdownSheet(
    BuildContext context,
    AppProvider appProvider, {
    required String title,
    required List<Tenant> tenants,
    required bool isPartial,
  }) {
    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return DraggableScrollableSheet(
          initialChildSize: 0.55,
          minChildSize: 0.35,
          maxChildSize: 0.85,
          expand: false,
          builder: (_, scrollController) {
            return Column(
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: const Color(0xFFE2E8F0),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(20, 16, 20, 12),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          color: Color(0xFF0F172A),
                        ),
                      ),
                      Text(
                        '${tenants.length} tenant(s)',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w600,
                          color: Color(0xFF64748B),
                        ),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1, color: Color(0xFFF1F5F9)),
                Expanded(
                  child: tenants.isEmpty
                      ? Center(
                          child: Text(
                            isPartial
                                ? 'No partially paid tenants'
                                : 'No fully cleared tenants',
                            style: const TextStyle(
                              fontSize: 14,
                              color: Color(0xFF94A3B8),
                            ),
                          ),
                        )
                      : ListView.separated(
                          controller: scrollController,
                          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                          itemCount: tenants.length,
                          separatorBuilder: (_, __) => const Divider(height: 1, color: Color(0xFFF1F5F9)),
                          itemBuilder: (_, index) {
                            final tenant = tenants[index];
                            final room = appProvider.rooms
                                .where((r) => r.id == tenant.roomId)
                                .firstOrNull;
                            final roomLabel = room != null ? 'Room ${room.number}' : 'Unassigned';
                            final double paid = _showBills
                                ? tenant.totalPaidBills
                                : (isPartial
                                    ? math.max(0.0, tenant.rentAmount - tenant.pendingRentAmount)
                                    : tenant.rentAmount);
                            final double remaining = _showBills
                                ? tenant.totalPendingBills
                                : tenant.pendingRentAmount;

                            return ListTile(
                              contentPadding: const EdgeInsets.symmetric(horizontal: 4, vertical: 4),
                              leading: CircleAvatar(
                                backgroundColor: isPartial
                                    ? const Color(0xFFFFFBEB)
                                    : const Color(0xFFF0FDF4),
                                child: Text(
                                  tenant.name.isNotEmpty ? tenant.name[0].toUpperCase() : 'T',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: isPartial
                                        ? const Color(0xFFD97706)
                                        : const Color(0xFF16A34A),
                                  ),
                                ),
                              ),
                              title: Text(
                                tenant.name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w600,
                                  fontSize: 14,
                                  color: Color(0xFF0F172A),
                                ),
                              ),
                              subtitle: Text(
                                roomLabel,
                                style: const TextStyle(fontSize: 12, color: Color(0xFF64748B)),
                              ),
                              trailing: Column(
                                mainAxisAlignment: MainAxisAlignment.center,
                                crossAxisAlignment: CrossAxisAlignment.end,
                                children: [
                                  Text(
                                    'Paid ₹${paid.toStringAsFixed(0)}',
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
                                      color: isPartial
                                          ? const Color(0xFFD97706)
                                          : const Color(0xFF16A34A),
                                    ),
                                  ),
                                  if (isPartial)
                                    Text(
                                      'Due ₹${remaining.toStringAsFixed(0)}',
                                      style: const TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: AppTheme.danger,
                                      ),
                                    ),
                                ],
                              ),
                              onTap: () {
                                Navigator.of(ctx).pop();
                                context.push('/tenants/${tenant.id}');
                              },
                            );
                          },
                        ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}
