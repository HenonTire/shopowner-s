import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shop_manager/core/errors/app_exception.dart';
import 'package:shop_manager/models/dashboard_drawer_models.dart';
import 'package:shop_manager/models/product.dart';
import 'package:shop_manager/models/weekly_report.dart';
import 'package:shop_manager/pages/dashboard_drawer_navigation.dart';
import 'package:shop_manager/providers/analytics_provider.dart';
import 'package:shop_manager/providers/product_providers.dart';
import 'package:shop_manager/providers/shop_analytics_trend.dart';
import 'package:shop_manager/providers/weekly_report_providers.dart';
import 'package:shop_manager/theme/app_themes.dart';
import 'package:shop_manager/widgets/shop_owner_dashboard_drawer.dart';
import 'package:shop_manager/widgets/refresh_error_listener.dart';
import 'dart:typed_data';

import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

enum _ReportRange { daily, weekly, monthly, yearly }

extension _ReportRangeLabel on _ReportRange {
  String get label {
    switch (this) {
      case _ReportRange.daily:
        return 'Daily';
      case _ReportRange.weekly:
        return 'Weekly';
      case _ReportRange.monthly:
        return 'Monthly';
      case _ReportRange.yearly:
        return 'Yearly';
    }
  }

  String get periodHeader {
    switch (this) {
      case _ReportRange.daily:
        return 'Day';
      case _ReportRange.weekly:
        return 'Week';
      case _ReportRange.monthly:
        return 'Month';
      case _ReportRange.yearly:
        return 'Year';
    }
  }

  /// Matches the backend's `?period=` query param values exactly.
  String get apiPeriod => name;

  /// How many rows to request/show for each range.
  int get rowLimit {
    switch (this) {
      case _ReportRange.daily:
        return 7;
      case _ReportRange.weekly:
        return 8;
      case _ReportRange.monthly:
        return 12;
      case _ReportRange.yearly:
        return 5;
    }
  }
}

class _SalesReportRow {
  const _SalesReportRow({
    required this.period,
    required this.sales,
    required this.orders,
  });

  final String period;
  final double sales;
  final int orders;

  double get averageBasket => orders == 0 ? 0 : sales / orders;
}

class ReportPage extends ConsumerStatefulWidget {
  const ReportPage({super.key, this.isDarkMode = false, this.onThemeChanged});

  final bool isDarkMode;
  final ValueChanged<bool>? onThemeChanged;

  @override
  ConsumerState<ReportPage> createState() => _ReportPageState();
}

class _ReportPageState extends ConsumerState<ReportPage> {
  static const List<String> _monthNames = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  static const List<String> _dayLabels = <String>[
    'Mon',
    'Tue',
    'Wed',
    'Thu',
    'Fri',
    'Sat',
    'Sun',
  ];

  _ReportRange _selectedRange = _ReportRange.daily;

  String _formatInteger(int value) {
    final String raw = value.abs().toString();
    final StringBuffer buffer = StringBuffer();
    for (int i = 0; i < raw.length; i++) {
      final int indexFromEnd = raw.length - i;
      buffer.write(raw[i]);
      if (indexFromEnd > 1 && indexFromEnd % 3 == 1) {
        buffer.write(',');
      }
    }
    return value < 0 ? '-${buffer.toString()}' : buffer.toString();
  }

  String _formatCurrency(double value) {
    final String fixed = value.abs().toStringAsFixed(2);
    final List<String> parts = fixed.split('.');
    final int whole = int.tryParse(parts.first) ?? 0;
    final String formattedWhole = _formatInteger(whole);
    final String sign = value < 0 ? '-' : '';
    return 'ETB $sign$formattedWhole.${parts.last}';
  }

  String _formatPercent(double value) {
    final double percent = value * 100;
    final String sign = percent > 0
        ? '+'
        : percent < 0
        ? '-'
        : '';
    return '$sign${percent.abs().toStringAsFixed(1)}%';
  }

  bool _exporting = false;

  Future<List<_SalesReportRow>> _rowsForExport(WeeklyReport report) async {
    if (_selectedRange == _ReportRange.daily) {
      return _dailyRows(report);
    }
    final List<ShopAnalyticsTrendPoint> points = await ref.read(
      shopTrendProvider((
        period: _selectedRange.apiPeriod,
        limit: _selectedRange.rowLimit,
      )).future,
    );
    return _rowsFromTrend(points, _selectedRange);
  }

  Future<void> _exportReport(WeeklyReport report) async {
    if (_exporting) return;
    setState(() => _exporting = true);
    try {
      final List<_SalesReportRow> rows = await _rowsForExport(report);
      final double stockValue = ref
          .read(productsProvider)
          .maybeWhen(
            data: (List<Product> products) => products.fold<double>(
              0,
              (double sum, Product p) => sum + (p.price * p.stock),
            ),
            orElse: () => 0,
          );

      final pw.Document doc = pw.Document();
      doc.addPage(
        pw.MultiPage(
          pageFormat: PdfPageFormat.a4,
          build: (pw.Context context) => <pw.Widget>[
            pw.Text(
              'Sales Report - ${_selectedRange.label}',
              style: pw.TextStyle(fontSize: 20, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 4),
            pw.Text(
              'Generated ${DateTime.now().toLocal().toString().split('.').first}',
              style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
            ),
            pw.SizedBox(height: 16),
            pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: <pw.Widget>[
                _pdfSummaryBox(
                  'Total sales',
                  _formatCurrency(report.totalSales),
                ),
                _pdfSummaryBox(
                  'Total orders',
                  _formatInteger(report.totalOrders),
                ),
                _pdfSummaryBox(
                  'Growth rate',
                  _formatPercent(report.growthRate),
                ),
                _pdfSummaryBox('Inventory value', _formatCurrency(stockValue)),
              ],
            ),
            pw.SizedBox(height: 20),
            pw.Text(
              'Sales Report Table',
              style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 8),
            pw.TableHelper.fromTextArray(
              headerStyle: pw.TextStyle(
                fontWeight: pw.FontWeight.bold,
                fontSize: 10,
              ),
              cellStyle: const pw.TextStyle(fontSize: 10),
              headerDecoration: const pw.BoxDecoration(
                color: PdfColors.grey300,
              ),
              cellAlignments: const <int, pw.Alignment>{
                0: pw.Alignment.centerLeft,
                1: pw.Alignment.centerRight,
                2: pw.Alignment.centerRight,
                3: pw.Alignment.centerRight,
              },
              headers: <String>[
                _selectedRange.periodHeader,
                'Orders',
                'Sales',
                'Avg Basket',
              ],
              data: rows
                  .map(
                    (_SalesReportRow row) => <String>[
                      row.period,
                      _formatInteger(row.orders),
                      _formatCurrency(row.sales),
                      _formatCurrency(row.averageBasket),
                    ],
                  )
                  .toList(),
            ),
          ],
        ),
      );

      final Uint8List bytes = await doc.save();
      if (!mounted) return;
      await Printing.sharePdf(
        bytes: bytes,
        filename: 'sales_report_${_selectedRange.apiPeriod}.pdf',
      );
    } catch (e) {
      if (!mounted) return;
      final ColorScheme scheme = Theme.of(context).colorScheme;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            safeUserMessage(e),
            style: AppThemes.poppins(
              context,
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: scheme.onInverseSurface,
            ),
          ),
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _exporting = false);
    }
  }

  pw.Widget _pdfSummaryBox(String label, String value) {
    return pw.Expanded(
      child: pw.Container(
        margin: const pw.EdgeInsets.only(right: 6),
        padding: const pw.EdgeInsets.all(8),
        decoration: pw.BoxDecoration(
          border: pw.Border.all(color: PdfColors.grey400),
          borderRadius: pw.BorderRadius.circular(6),
        ),
        child: pw.Column(
          crossAxisAlignment: pw.CrossAxisAlignment.start,
          children: <pw.Widget>[
            pw.Text(
              label,
              style: const pw.TextStyle(fontSize: 8, color: PdfColors.grey700),
            ),
            pw.SizedBox(height: 2),
            pw.Text(
              value,
              style: pw.TextStyle(fontSize: 11, fontWeight: pw.FontWeight.bold),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _refresh() async {
    ref.invalidate(weeklyReportProvider);
    ref.invalidate(productsProvider);
    ref.invalidate(shopTrendProvider);
    await Future.wait<void>(<Future<void>>[
      ref.read(weeklyReportProvider.future).then((_) {}),
      ref.read(productsProvider.future).then((_) {}),
    ]);
  }

  Widget _buildSideMenu(BuildContext context) {
    return ShopOwnerDashboardDrawer(
      isDarkMode: widget.isDarkMode,
      onThemeChanged: widget.onThemeChanged,
      shopName: 'Shikela Shop',
      ownerName: 'Henon Manager',
      businessStatus: 'Business Active',
      subscriptionLabel: 'VIP Pro',
      onClose: () => Navigator.of(context).pop(),
      onMenuItemSelected: (DashboardDrawerItemId itemId) {
        Navigator.of(context).pop();
        handleDashboardDrawerItemTap(context, itemId);
      },
      onQuickActionSelected: (DashboardQuickActionId quickActionId) {
        Navigator.of(context).pop();
        handleDashboardQuickActionTap(context, quickActionId);
      },
    );
  }

  Widget _summaryCard(
    BuildContext context, {
    required String label,
    required String value,
    required IconData icon,
  }) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.14)),
      ),
      child: Row(
        children: <Widget>[
          Icon(icon, color: scheme.primary, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppThemes.poppins(
                    context,
                    fontSize: 10,
                    color: scheme.onSurface.withValues(alpha: 0.66),
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppThemes.poppins(
                    context,
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionCard(BuildContext context, {required Widget child}) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.primary.withValues(alpha: 0.06),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.14)),
      ),
      child: child,
    );
  }

  Widget _sectionTitle(BuildContext context, String title) {
    return Text(
      title,
      style: AppThemes.poppins(
        context,
        fontSize: 16,
        fontWeight: FontWeight.w700,
      ),
    );
  }

  String _periodLabel(DateTime date, _ReportRange range) {
    switch (range) {
      case _ReportRange.daily:
        return _dayLabels[date.weekday - 1];
      case _ReportRange.weekly:
        return 'Wk of ${date.day}/${date.month}';
      case _ReportRange.monthly:
        return '${_monthNames[date.month - 1]} ${date.year}';
      case _ReportRange.yearly:
        return '${date.year}';
    }
  }

  List<_SalesReportRow> _dailyRows(WeeklyReport report) {
    return report.points
        .map(
          (WeeklyReportPoint point) => _SalesReportRow(
            period: point.dayLabel,
            sales: point.sales,
            orders: point.orders,
          ),
        )
        .toList(growable: false);
  }

  List<_SalesReportRow> _rowsFromTrend(
    List<ShopAnalyticsTrendPoint> points,
    _ReportRange range,
  ) {
    return points
        .map(
          (ShopAnalyticsTrendPoint point) => _SalesReportRow(
            period: _periodLabel(point.period, range),
            sales: point.revenue,
            orders: point.ordersCount,
          ),
        )
        .toList(growable: false);
  }

  Widget _rangeSelector(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    const double spacing = 6;
    return Row(
      children: List<Widget>.generate(_ReportRange.values.length, (int index) {
        final _ReportRange range = _ReportRange.values[index];
        final bool selected = _selectedRange == range;
        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(
              right: index == _ReportRange.values.length - 1 ? 0 : spacing,
            ),
            child: ChoiceChip(
              label: Center(
                child: Text(
                  range.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppThemes.poppins(
                    context,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                    color: selected
                        ? scheme.onPrimary
                        : scheme.onSurface.withValues(alpha: 0.75),
                  ),
                ),
              ),
              labelPadding: const EdgeInsets.symmetric(horizontal: 2),
              padding: EdgeInsets.zero,
              visualDensity: VisualDensity.compact,
              materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              selected: selected,
              onSelected: (_) {
                if (!selected) {
                  setState(() {
                    _selectedRange = range;
                  });
                }
              },
              selectedColor: scheme.primary,
              backgroundColor: scheme.surface,
              side: BorderSide(color: scheme.primary.withValues(alpha: 0.24)),
            ),
          ),
        );
      }),
    );
  }

  Widget _salesTable(BuildContext context, List<_SalesReportRow> rows) {
    final ColorScheme scheme = Theme.of(context).colorScheme;

    return Container(
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: scheme.primary.withValues(alpha: 0.14)),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: DataTable(
          headingRowHeight: 42,
          dataRowMinHeight: 46,
          dataRowMaxHeight: 56,
          headingRowColor: WidgetStatePropertyAll(
            scheme.primary.withValues(alpha: 0.08),
          ),
          columns: <DataColumn>[
            DataColumn(
              label: Text(
                _selectedRange.periodHeader,
                style: AppThemes.poppins(
                  context,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            DataColumn(
              label: Text(
                'Orders',
                style: AppThemes.poppins(
                  context,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            DataColumn(
              label: Text(
                'Sales',
                style: AppThemes.poppins(
                  context,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            DataColumn(
              label: Text(
                'Avg Basket',
                style: AppThemes.poppins(
                  context,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ],
          rows: rows
              .map(
                (_SalesReportRow row) => DataRow(
                  cells: <DataCell>[
                    DataCell(
                      SizedBox(
                        width: 96,
                        child: Text(
                          row.period,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: AppThemes.poppins(
                            context,
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                    DataCell(
                      Text(
                        _formatInteger(row.orders),
                        style: AppThemes.poppins(
                          context,
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                    DataCell(
                      Text(
                        _formatCurrency(row.sales),
                        style: AppThemes.poppins(
                          context,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    DataCell(
                      Text(
                        _formatCurrency(row.averageBasket),
                        style: AppThemes.poppins(
                          context,
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
              )
              .toList(growable: false),
        ),
      ),
    );
  }

  Widget _tableLoading() {
    return const Padding(
      padding: EdgeInsets.symmetric(vertical: 28),
      child: Center(child: CircularProgressIndicator()),
    );
  }

  Widget _tableError(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 20),
      child: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.cloud_off_rounded, size: 26, color: scheme.primary),
            const SizedBox(height: 6),
            Text(
              'Could not load ${_selectedRange.label.toLowerCase()} report.',
              style: AppThemes.poppins(
                context,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }

  /// Builds the sales table for the currently selected range. Daily uses
  /// the same WeeklyReport data as the summary cards; weekly/monthly/yearly
  /// pull real aggregates from the backend's period analytics tables.
  Widget _buildTable(BuildContext context, WeeklyReport report) {
    if (_selectedRange == _ReportRange.daily) {
      return _salesTable(context, _dailyRows(report));
    }

    final AsyncValue<List<ShopAnalyticsTrendPoint>> trendAsync = ref.watch(
      shopTrendProvider((
        period: _selectedRange.apiPeriod,
        limit: _selectedRange.rowLimit,
      )),
    );
    final provider = shopTrendProvider((
      period: _selectedRange.apiPeriod,
      limit: _selectedRange.rowLimit,
    ));
    listenForRefreshFailure(
      ref,
      context,
      provider,
      () => ref.invalidate(provider),
    );

    return trendAsync.when(
      loading: _tableLoading,
      error: (Object error, StackTrace stackTrace) => _tableError(context),
      data: (List<ShopAnalyticsTrendPoint> points) {
        return _salesTable(context, _rowsFromTrend(points, _selectedRange));
      },
      skipError: true,
    );
  }

  Widget _errorView(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Center(
      child: _sectionCard(
        context,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(Icons.cloud_off_rounded, size: 34, color: scheme.primary),
            const SizedBox(height: 8),
            Text(
              'Could not load reports.',
              style: AppThemes.poppins(
                context,
                fontSize: 14,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 10),
            TextButton.icon(
              onPressed: _refresh,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Retry'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool isDark = Theme.of(context).brightness == Brightness.dark;
    final Color bgTop = isDark
        ? const Color(0xFF172026)
        : const Color(0xFFEAF5EE);
    final Color bgBottom = scheme.surface;
    final AsyncValue<WeeklyReport> weeklyAsync = ref.watch(
      weeklyReportProvider,
    );
    final AsyncValue<List<Product>> productsAsync = ref.watch(productsProvider);
    listenForRefreshFailure(
      ref,
      context,
      weeklyReportProvider,
      () => ref.invalidate(weeklyReportProvider),
    );
    listenForRefreshFailure(
      ref,
      context,
      productsProvider,
      () => ref.invalidate(productsProvider),
    );

    return Scaffold(
      backgroundColor: bgBottom,
      endDrawer: _buildSideMenu(context),
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[bgTop, bgBottom, bgBottom],
            stops: const <double>[0.0, 0.22, 1.0],
          ),
        ),
        child: SafeArea(
          child: RefreshIndicator(
            onRefresh: _refresh,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
              child: weeklyAsync.when(
                loading: () => const Center(child: CircularProgressIndicator()),
                error: (Object error, StackTrace stackTrace) =>
                    _errorView(context),
                data: (WeeklyReport report) {
                  return productsAsync.when(
                    loading: () =>
                        const Center(child: CircularProgressIndicator()),
                    error: (Object error, StackTrace stackTrace) =>
                        _errorView(context),
                    data: (List<Product> products) {
                      final double stockValue = products.fold<double>(
                        0,
                        (double sum, Product p) => sum + (p.price * p.stock),
                      );

                      return CustomScrollView(
                        physics: const AlwaysScrollableScrollPhysics(),
                        slivers: <Widget>[
                          SliverToBoxAdapter(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: <Widget>[
                                Row(
                                  children: <Widget>[
                                    Expanded(
                                      child: Text(
                                        'Reports',
                                        style: AppThemes.poppins(
                                          context,
                                          fontSize: 24,
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                    IconButton(
                                      tooltip: 'Export as PDF',
                                      onPressed: _exporting
                                          ? null
                                          : () => _exportReport(report),
                                      icon: _exporting
                                          ? SizedBox(
                                              height: 18,
                                              width: 18,
                                              child: CircularProgressIndicator(
                                                strokeWidth: 2,
                                                color: scheme.primary,
                                              ),
                                            )
                                          : Icon(
                                              Icons.ios_share_rounded,
                                              color: scheme.primary,
                                            ),
                                    ),
                                    IconButton(
                                      onPressed: _refresh,
                                      icon: Icon(
                                        Icons.refresh_rounded,
                                        color: scheme.primary,
                                      ),
                                    ),
                                    Builder(
                                      builder: (BuildContext innerContext) {
                                        return Container(
                                          decoration: BoxDecoration(
                                            color: scheme.primary.withValues(
                                              alpha: 0.08,
                                            ),
                                            borderRadius: BorderRadius.circular(
                                              12,
                                            ),
                                          ),
                                          child: IconButton(
                                            tooltip: 'Open menu',
                                            onPressed: () => Scaffold.of(
                                              innerContext,
                                            ).openEndDrawer(),
                                            icon: Icon(
                                              Icons.tune_rounded,
                                              color: scheme.primary,
                                            ),
                                          ),
                                        );
                                      },
                                    ),
                                  ],
                                ),
                                Text(
                                  'Sales report table by day, week, month, and year.',
                                  style: AppThemes.poppins(
                                    context,
                                    fontSize: 13,
                                    color: scheme.onSurface.withValues(
                                      alpha: 0.7,
                                    ),
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                                const SizedBox(height: 18),
                                GridView.count(
                                  shrinkWrap: true,
                                  physics: const NeverScrollableScrollPhysics(),
                                  crossAxisCount: 2,
                                  crossAxisSpacing: 10,
                                  mainAxisSpacing: 10,
                                  childAspectRatio: 2.25,
                                  children: <Widget>[
                                    _summaryCard(
                                      context,
                                      label: 'Total sales',
                                      value: _formatCurrency(report.totalSales),
                                      icon: Icons.payments_rounded,
                                    ),
                                    _summaryCard(
                                      context,
                                      label: 'Total orders',
                                      value: _formatInteger(report.totalOrders),
                                      icon: Icons.receipt_long_rounded,
                                    ),
                                    _summaryCard(
                                      context,
                                      label: 'Growth rate',
                                      value: _formatPercent(report.growthRate),
                                      icon: Icons.trending_up_rounded,
                                    ),
                                    _summaryCard(
                                      context,
                                      label: 'Inventory value',
                                      value: _formatCurrency(stockValue),
                                      icon: Icons.inventory_rounded,
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 12),
                                _sectionCard(
                                  context,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: <Widget>[
                                      _sectionTitle(
                                        context,
                                        'Sales Report Table',
                                      ),
                                      const SizedBox(height: 1),
                                      _rangeSelector(context),
                                      const SizedBox(height: 18),
                                      Text(
                                        'Live sales data across all ranges.',
                                        style: AppThemes.poppins(
                                          context,
                                          fontSize: 10,
                                          color: scheme.onSurface.withValues(
                                            alpha: 0.65,
                                          ),
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                      const SizedBox(height: 18),
                                      _buildTable(context, report),
                                    ],
                                  ),
                                ),
                                const SizedBox(height: 16),
                              ],
                            ),
                          ),
                        ],
                      );
                    },
                    skipError: true,
                  );
                },
                skipError: true,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
