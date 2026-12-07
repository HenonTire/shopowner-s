import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shop_manager/models/earnings.dart';
import 'package:shop_manager/providers/earnings_providers.dart';
import 'package:shop_manager/services/earnings_repository.dart';
import 'package:shop_manager/theme/app_themes.dart';
import 'package:shop_manager/core/errors/app_exception.dart';
import 'package:shop_manager/widgets/refresh_error_listener.dart';

class EarningsPayoutsPage extends ConsumerStatefulWidget {
  const EarningsPayoutsPage({
    super.key,
    this.isDarkMode = false,
    this.onThemeChanged,
  });

  final bool isDarkMode;
  final ValueChanged<bool>? onThemeChanged;

  @override
  ConsumerState<EarningsPayoutsPage> createState() =>
      _EarningsPayoutsPageState();
}

class _EarningsPayoutsPageState extends ConsumerState<EarningsPayoutsPage>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final TextEditingController _searchController = TextEditingController();
  EarningStatus? _statusFilter;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void dispose() {
    _tabController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _refresh() async {
    ref.invalidate(earningsDashboardProvider);
    ref.invalidate(payoutsProvider);
    await Future.wait<void>(<Future<void>>[
      ref.read(earningsDashboardProvider.future).then((_) {}),
      ref.read(payoutsProvider.future).then((_) {}),
    ]);
  }

  void _applyQuery({int? page}) {
    final EarningsQuery current = ref.read(earningsQueryProvider);
    ref.read(earningsQueryProvider.notifier).state = current.copyWith(
      page: page ?? 1,
      search: _searchController.text,
      status: _statusFilter,
      clearStatus: _statusFilter == null,
    );
  }

  void _clearFilters() {
    setState(() {
      _searchController.clear();
      _statusFilter = null;
    });
    _applyQuery();
  }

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
    final String sign = value < 0 ? '-' : '';
    return 'ETB $sign${_formatInteger(whole)}.${parts.last}';
  }

  String _formatDate(DateTime value) {
    const List<String> months = <String>[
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
    return '${months[value.month - 1]} ${value.day}, ${value.year}';
  }

  String _shortId(String? id) {
    if (id == null || id.isEmpty) return '-';
    return id.length <= 8 ? id : id.substring(0, 8);
  }

  Color _muted(BuildContext context) {
    final ThemeData theme = Theme.of(context);
    return theme.colorScheme.onSurface.withValues(
      alpha: theme.brightness == Brightness.dark ? 0.76 : 0.64,
    );
  }

  Color _statusColor(Object status) {
    if (status == EarningStatus.available || status == PayoutStatus.completed) {
      return const Color(0xFF1B8F4D);
    }
    if (status == EarningStatus.pendingPayout ||
        status == PayoutStatus.requested ||
        status == PayoutStatus.processing) {
      return const Color(0xFFB7791F);
    }
    if (status == EarningStatus.paidOut) {
      return const Color(0xFF2563EB);
    }
    return const Color(0xFFB42318);
  }

  Widget _statusBadge(BuildContext context, String label, Color color) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: AppThemes.poppins(
          context,
          fontSize: 9.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }

  // ── Shared card chrome ──
  Widget _card(
    BuildContext context, {
    required Widget child,
    EdgeInsets? padding,
  }) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: padding ?? const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.4),
          width: 0.2,
        ),
      ),
      child: child,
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
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: scheme.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.4),
          width: 0.2,
        ),
      ),
      child: Row(
        children: <Widget>[
          Container(
            height: 36,
            width: 36,
            decoration: BoxDecoration(
              color: scheme.primary.withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(11),
            ),
            child: Icon(icon, size: 18, color: scheme.primary),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.center,
              children: <Widget>[
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppThemes.poppins(
                    context,
                    fontSize: 10,
                    color: _muted(context),
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  value,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppThemes.poppins(
                    context,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _loadingView() => const Center(child: CircularProgressIndicator());

  Widget _errorView(BuildContext context, Object error) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(20),
        child: _card(
          context,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(Icons.cloud_off_rounded, color: scheme.primary, size: 34),
              const SizedBox(height: 10),
              Text(
                'Could not load payment data.',
                textAlign: TextAlign.center,
                style: AppThemes.poppins(
                  context,
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                safeUserMessage(error),
                textAlign: TextAlign.center,
                maxLines: 3,
                overflow: TextOverflow.ellipsis,
                style: AppThemes.poppins(
                  context,
                  fontSize: 11,
                  color: _muted(context),
                  fontWeight: FontWeight.w500,
                ),
              ),
              const SizedBox(height: 12),
              TextButton.icon(
                onPressed: _refresh,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text('Retry'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ── Filters ──
  Widget _filters(BuildContext context, PaginatedEarnings history) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final bool hasActiveFilters =
        _statusFilter != null || _searchController.text.isNotEmpty;

    final OutlineInputBorder inputBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(12),
      borderSide: BorderSide(
        color: scheme.outlineVariant.withValues(alpha: 0.2),
        width: 0.2,
      ),
    );

    return _card(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          TextField(
            controller: _searchController,
            textInputAction: TextInputAction.search,
            onSubmitted: (_) => _applyQuery(),
            style: const TextStyle(fontSize: 13),
            decoration: InputDecoration(
              hintText: 'Search by role',
              hintStyle: TextStyle(
                fontSize: 13,
                color: scheme.onSurface.withValues(alpha: 0.38),
              ),
              prefixIcon: Icon(
                Icons.search_rounded,
                size: 20,
                color: scheme.onSurface.withValues(alpha: 0.38),
              ),
              suffixIcon: IconButton(
                tooltip: 'Search',
                onPressed: _applyQuery,
                icon: Icon(
                  Icons.arrow_forward_rounded,
                  size: 18,
                  color: scheme.primary.withValues(alpha: 0.8),
                ),
              ),
              filled: true,
              fillColor: scheme.surfaceContainerHighest.withValues(alpha: 0.3),
              contentPadding: const EdgeInsets.symmetric(
                vertical: 14,
                horizontal: 16,
              ),
              border: inputBorder,
              enabledBorder: inputBorder,
              focusedBorder: inputBorder.copyWith(
                borderSide: BorderSide(
                  color: scheme.primary.withValues(alpha: 0.2),
                ),
              ),
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              Expanded(
                child: DropdownButtonFormField<EarningStatus?>(
                  initialValue: _statusFilter,
                  style: TextStyle(fontSize: 12, color: scheme.onSurface),
                  decoration: InputDecoration(
                    filled: false,

                    contentPadding: const EdgeInsets.symmetric(
                      vertical: 0,
                      horizontal: 10,
                    ),
                    isDense: true,
                    border: inputBorder,
                    enabledBorder: inputBorder,
                    focusedBorder: inputBorder.copyWith(
                      borderSide: BorderSide(
                        color: scheme.primary.withValues(alpha: 0.65),
                      ),
                    ),
                  ),
                  items: <DropdownMenuItem<EarningStatus?>>[
                    const DropdownMenuItem<EarningStatus?>(
                      value: null,
                      child: Text(
                        'All statuses',
                        style: TextStyle(fontSize: 12),
                      ),
                    ),
                    ...EarningStatus.values.map(
                      (EarningStatus s) => DropdownMenuItem<EarningStatus?>(
                        value: s,
                        child: Text(
                          s.label,
                          style: const TextStyle(fontSize: 12),
                        ),
                      ),
                    ),
                  ],
                  onChanged: (EarningStatus? value) {
                    setState(() => _statusFilter = value);
                    _applyQuery();
                  },
                ),
              ),
              const SizedBox(width: 8),
              _actionIconBtn(
                context,
                icon: Icons.close_rounded,
                tooltip: 'Clear filters',
                onTap: _clearFilters,
                danger: true,
              ),
            ],
          ),
          if (hasActiveFilters) ...<Widget>[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: <Widget>[
                if (_searchController.text.isNotEmpty)
                  _filterChip(
                    context,
                    label: _searchController.text,
                    icon: Icons.search_rounded,
                    onRemove: () {
                      setState(() => _searchController.clear());
                      _applyQuery();
                    },
                  ),
                if (_statusFilter != null)
                  _filterChip(
                    context,
                    label: _statusFilter!.label,
                    icon: Icons.filter_alt_rounded,
                    onRemove: () {
                      setState(() => _statusFilter = null);
                      _applyQuery();
                    },
                  ),
              ],
            ),
          ],
          const SizedBox(height: 10),
          Text(
            '${history.total} records',
            style: AppThemes.poppins(
              context,
              fontSize: 11,
              color: scheme.onSurface.withValues(alpha: 0.45),
            ),
          ),
        ],
      ),
    );
  }

  Widget _actionIconBtn(
    BuildContext context, {
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
    bool danger = false,
  }) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Tooltip(
      message: tooltip,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          width: 40,
          height: 40,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: danger
                  ? scheme.error.withValues(alpha: 0.3)
                  : scheme.outlineVariant.withValues(alpha: 0.6),
              width: 0.7,
            ),
            color: danger
                ? scheme.error.withValues(alpha: 0.06)
                : scheme.surfaceContainerHighest.withValues(alpha: 0.3),
          ),
          child: Icon(
            icon,
            size: 18,
            color: danger
                ? scheme.error
                : scheme.onSurface.withValues(alpha: 0.55),
          ),
        ),
      ),
    );
  }

  Widget _filterChip(
    BuildContext context, {
    required String label,
    required IconData icon,
    required VoidCallback onRemove,
  }) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return GestureDetector(
      onTap: onRemove,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
        decoration: BoxDecoration(
          color: scheme.primary.withValues(alpha: 0.09),
          borderRadius: BorderRadius.circular(999),
          border: Border.all(
            color: scheme.primary.withValues(alpha: 0.22),
            width: 0.2,
          ),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(icon, size: 12, color: scheme.primary),
            const SizedBox(width: 5),
            ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 100),
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppThemes.poppins(
                  context,
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: scheme.primary,
                ),
              ),
            ),
            const SizedBox(width: 5),
            Icon(Icons.close_rounded, size: 10, color: scheme.primary),
          ],
        ),
      ),
    );
  }

  // ── Earnings list (was DataTable) ──
  Widget _earningsList(BuildContext context, PaginatedEarnings history) {
    if (history.items.isEmpty) {
      return _emptyState(
        context,
        'No earnings found',
        Icons.receipt_long_outlined,
      );
    }
    return Column(
      children: history.items.map((EarningRecord row) {
        final Color statusColor = _statusColor(row.status);
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _card(
            context,
            padding: const EdgeInsets.all(14),
            child: Row(
              children: <Widget>[
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.10),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(
                    Icons.payments_rounded,
                    size: 18,
                    color: statusColor,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        row.role.isEmpty ? 'Earning' : row.role,
                        style: AppThemes.poppins(
                          context,
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        '${_formatDate(row.date)} · #${_shortId(row.orderId)}',
                        style: AppThemes.poppins(
                          context,
                          fontSize: 10.5,
                          color: _muted(context),
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: <Widget>[
                    Text(
                      _formatCurrency(row.amount),
                      style: AppThemes.poppins(
                        context,
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 5),
                    _statusBadge(context, row.status.label, statusColor),
                  ],
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  // ── Payouts list (was DataTable) ──
  Widget _payoutsList(BuildContext context, PaginatedPayouts payouts) {
    if (payouts.items.isEmpty) {
      return _emptyState(
        context,
        'No payout requests yet',
        Icons.account_balance_outlined,
      );
    }
    return Column(
      children: payouts.items.map((PayoutRecord row) {
        final Color statusColor = _statusColor(row.status);
        return Padding(
          padding: const EdgeInsets.only(bottom: 10),
          child: _card(
            context,
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Container(
                      width: 38,
                      height: 38,
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.10),
                        borderRadius: BorderRadius.circular(11),
                      ),
                      child: Icon(
                        Icons.account_balance_wallet_rounded,
                        size: 18,
                        color: statusColor,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            _formatCurrency(row.amount),
                            style: AppThemes.poppins(
                              context,
                              fontSize: 13,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          const SizedBox(height: 3),
                          Text(
                            _formatDate(row.requestDate),
                            style: AppThemes.poppins(
                              context,
                              fontSize: 10.5,
                              color: _muted(context),
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                    _statusBadge(context, row.status.label, statusColor),
                  ],
                ),
                const SizedBox(height: 10),
                Divider(
                  height: 1,
                  color: Theme.of(
                    context,
                  ).colorScheme.outlineVariant.withValues(alpha: 0.4),
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: _payoutMeta(
                        context,
                        label: 'Method',
                        value: row.payoutMethod.isEmpty
                            ? '-'
                            : row.payoutMethod,
                      ),
                    ),
                    Expanded(
                      child: _payoutMeta(
                        context,
                        label: 'Account',
                        value: row.payoutAccount.isEmpty
                            ? '-'
                            : row.payoutAccount,
                      ),
                    ),
                    Expanded(
                      child: _payoutMeta(
                        context,
                        label: 'Reference',
                        value: row.providerReference?.isNotEmpty == true
                            ? row.providerReference!
                            : '-',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      }).toList(),
    );
  }

  Widget _payoutMeta(
    BuildContext context, {
    required String label,
    required String value,
  }) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label.toUpperCase(),
          style: AppThemes.poppins(
            context,
            fontSize: 8.5,
            fontWeight: FontWeight.w700,
            color: _muted(context),
          ).copyWith(letterSpacing: 0.6),
        ),
        const SizedBox(height: 3),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: AppThemes.poppins(
            context,
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _pagination(
    BuildContext context, {
    required int page,
    required int pageSize,
    required int total,
    required bool hasMore,
    required ValueChanged<int> onPageChange,
  }) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final int totalPages = pageSize == 0
        ? 1
        : (total / pageSize).ceil().clamp(1, 1 << 30);
    return Row(
      children: <Widget>[
        Text(
          'Page $page of $totalPages',
          style: AppThemes.poppins(
            context,
            fontSize: 12,
            color: _muted(context),
            fontWeight: FontWeight.w600,
          ),
        ),
        const Spacer(),
        _actionIconBtn(
          context,
          icon: Icons.chevron_left_rounded,
          tooltip: 'Previous page',
          onTap: page <= 1 ? () {} : () => onPageChange(page - 1),
        ),
        const SizedBox(width: 8),
        _actionIconBtn(
          context,
          icon: Icons.chevron_right_rounded,
          tooltip: 'Next page',
          onTap: !hasMore ? () {} : () => onPageChange(page + 1),
        ),
        if (scheme.brightness == Brightness.dark) const SizedBox.shrink(),
      ],
    );
  }

  Widget _earningsTab(BuildContext context, EarningsDashboard dashboard) {
    final EarningsSummary s = dashboard.summary;
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          GridView.count(
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            crossAxisCount: 2,
            crossAxisSpacing: 10,
            mainAxisSpacing: 10,
            childAspectRatio: 2.1,
            children: <Widget>[
              _summaryCard(
                context,
                label: 'Total Earnings',
                value: _formatCurrency(s.totalEarnings),
                icon: Icons.payments_rounded,
              ),
              _summaryCard(
                context,
                label: 'Available Balance',
                value: _formatCurrency(s.availableBalance),
                icon: Icons.account_balance_wallet_rounded,
              ),
              _summaryCard(
                context,
                label: 'Pending Payout',
                value: _formatCurrency(s.pendingEarnings),
                icon: Icons.hourglass_top_rounded,
              ),
              _summaryCard(
                context,
                label: 'Withdrawn Amount',
                value: _formatCurrency(s.withdrawnAmount),
                icon: Icons.outbox_rounded,
              ),
            ],
          ),
          const SizedBox(height: 14),
          _filters(context, dashboard.history),
          const SizedBox(height: 14),
          _earningsList(context, dashboard.history),
          const SizedBox(height: 10),
          _pagination(
            context,
            page: dashboard.history.page,
            pageSize: dashboard.history.pageSize,
            total: dashboard.history.total,
            hasMore: dashboard.history.hasMore,
            onPageChange: (int page) => _applyQuery(page: page),
          ),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _balanceCard(BuildContext context, EarningsDashboard dashboard) {
    final EarningsSummary s = dashboard.summary;
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return _card(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                child: Text(
                  'Current Balance',
                  style: AppThemes.poppins(
                    context,
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              ElevatedButton.icon(
                onPressed: s.availableBalance > 0
                    ? () => _showPayoutSheet(dashboard)
                    : null,
                style: ElevatedButton.styleFrom(
                  backgroundColor: scheme.primary,
                  foregroundColor: scheme.onPrimary,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.add_card_rounded, size: 18),
                label: const Text('Request'),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 10,
            runSpacing: 10,
            children: <Widget>[
              _balancePill(
                context,
                'Available',
                _formatCurrency(s.availableBalance),
              ),
              _balancePill(
                context,
                'Pending',
                _formatCurrency(s.pendingEarnings),
              ),
              _balancePill(
                context,
                'Withdrawn',
                _formatCurrency(s.withdrawnAmount),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _balancePill(BuildContext context, String label, String value) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return Container(
      width: 150,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest.withValues(alpha: 0.3),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: scheme.outlineVariant.withValues(alpha: 0.4),
          width: 0.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            label,
            style: AppThemes.poppins(
              context,
              fontSize: 10,
              color: _muted(context),
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppThemes.poppins(
              context,
              fontSize: 12,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _payoutsTab(
    BuildContext context,
    EarningsDashboard? dashboard,
    PaginatedPayouts payouts,
  ) {
    return RefreshIndicator(
      onRefresh: _refresh,
      child: ListView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          if (dashboard != null) ...<Widget>[
            _balanceCard(context, dashboard),
            const SizedBox(height: 16),
          ],
          Text(
            'Payout History',
            style: AppThemes.poppins(
              context,
              fontSize: 15,
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          _payoutsList(context, payouts),
          const SizedBox(height: 20),
        ],
      ),
    );
  }

  Widget _emptyState(BuildContext context, String title, IconData icon) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    return _card(
      context,
      child: Column(
        children: <Widget>[
          Icon(icon, size: 32, color: scheme.primary.withValues(alpha: 0.6)),
          const SizedBox(height: 8),
          Text(
            title,
            style: AppThemes.poppins(
              context,
              fontSize: 13,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _showPayoutSheet(EarningsDashboard dashboard) async {
    final EarningsRepository repository = ref.read(earningsRepositoryProvider);
    final bool? submitted = await showModalBottomSheet<bool>(
      context: context,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.only(
          topLeft: Radius.circular(24),
          topRight: Radius.circular(24),
        ),
      ),
      builder: (BuildContext sheetContext) {
        return _PayoutRequestSheet(
          availableBalance: dashboard.summary.availableBalance,
          availableBalanceLabel: _formatCurrency(
            dashboard.summary.availableBalance,
          ),
          onSubmit: (double? amount) {
            return repository.requestPayout(
              PayoutRequestPayload(amount: amount),
            );
          },
          onCheckOutcome: (double? amount) async {
            await _refresh();
            final PaginatedPayouts latest = await ref.read(
              payoutsProvider.future,
            );
            final double expectedAmount =
                amount ?? dashboard.summary.availableBalance;
            final DateTime cutoff = DateTime.now().subtract(
              const Duration(minutes: 5),
            );
            return latest.items.any(
              (PayoutRecord item) =>
                  item.requestDate.isAfter(cutoff) &&
                  (item.amount - expectedAmount).abs() < 0.01,
            );
          },
        );
      },
    );

    if (!mounted || submitted != true) return;
    await _refresh();
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(const SnackBar(content: Text('Payout request submitted.')));
  }

  // Header + pill tabs (replaces AppBar)
  Widget _buildHeader(BuildContext context, ColorScheme scheme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      child: Row(
        children: <Widget>[
          IconButton(
            tooltip: 'Back',
            onPressed: () => Navigator.of(context).pop(),
            icon: Icon(Icons.arrow_back, color: scheme.onSurface),
          ),
          Expanded(
            child: Text(
              'Earnings & Payouts',
              style: AppThemes.poppins(
                context,
                fontSize: 16,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
          _actionIconBtn(
            context,
            icon: Icons.refresh_rounded,
            tooltip: 'Refresh',
            onTap: _refresh,
          ),
        ],
      ),
    );
  }

  Widget _buildTabBar(BuildContext context, ColorScheme scheme) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Container(
        decoration: BoxDecoration(
          color: scheme.onSurface.withValues(alpha: 0.06),
          borderRadius: BorderRadius.circular(12),
        ),
        child: TabBar(
          controller: _tabController,
          indicator: BoxDecoration(
            color: scheme.surface,
            borderRadius: BorderRadius.circular(10),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.07),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          indicatorSize: TabBarIndicatorSize.tab,
          dividerColor: Colors.transparent,
          labelColor: scheme.primary,
          unselectedLabelColor: scheme.onSurface.withValues(alpha: 0.5),
          labelStyle: AppThemes.poppins(
            context,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
          unselectedLabelStyle: AppThemes.poppins(
            context,
            fontSize: 12,
            fontWeight: FontWeight.w500,
          ),
          padding: const EdgeInsets.all(4),
          tabs: const <Tab>[
            Tab(text: 'Earnings'),
            Tab(text: 'Payouts'),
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
    final AsyncValue<EarningsDashboard> dashboardAsync = ref.watch(
      earningsDashboardProvider,
    );
    final AsyncValue<PaginatedPayouts> payoutsAsync = ref.watch(
      payoutsProvider,
    );
    listenForRefreshFailure(
      ref,
      context,
      earningsDashboardProvider,
      () => ref.invalidate(earningsDashboardProvider),
    );
    listenForRefreshFailure(
      ref,
      context,
      payoutsProvider,
      () => ref.invalidate(payoutsProvider),
    );

    return Scaffold(
      backgroundColor: scheme.surface,
      body: Container(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: <Color>[bgTop, scheme.surface, scheme.surface],
            stops: const <double>[0.0, 0.18, 1.0],
          ),
        ),
        child: SafeArea(
          child: Column(
            children: <Widget>[
              _buildHeader(context, scheme),
              const SizedBox(height: 14),
              _buildTabBar(context, scheme),
              const SizedBox(height: 6),
              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: <Widget>[
                    dashboardAsync.when(
                      loading: _loadingView,
                      error: (Object error, StackTrace stackTrace) =>
                          _errorView(context, error),
                      data: (EarningsDashboard dashboard) =>
                          _earningsTab(context, dashboard),
                      skipError: true,
                    ),
                    payoutsAsync.when(
                      loading: _loadingView,
                      error: (Object error, StackTrace stackTrace) =>
                          _errorView(context, error),
                      data: (PaginatedPayouts payouts) =>
                          _payoutsTab(context, dashboardAsync.value, payouts),
                      skipError: true,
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
}

class _PayoutRequestSheet extends StatefulWidget {
  const _PayoutRequestSheet({
    required this.availableBalance,
    required this.availableBalanceLabel,
    required this.onSubmit,
    required this.onCheckOutcome,
  });

  final double availableBalance;
  final String availableBalanceLabel;
  final Future<void> Function(double? amount) onSubmit;
  final Future<bool> Function(double? amount) onCheckOutcome;

  @override
  State<_PayoutRequestSheet> createState() => _PayoutRequestSheetState();
}

class _PayoutRequestSheetState extends State<_PayoutRequestSheet> {
  late final TextEditingController _amountController;
  bool _submitting = false;
  String? _errorText;
  bool _outcomeUnknown = false;
  bool _checkingOutcome = false;

  @override
  void initState() {
    super.initState();
    _amountController = TextEditingController();
  }

  @override
  void dispose() {
    _amountController.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    if (_submitting) return;
    final String rawAmount = _amountController.text.trim();
    final double? amount = rawAmount.isEmpty
        ? null
        : double.tryParse(rawAmount);

    if (rawAmount.isNotEmpty && amount == null) {
      setState(() => _errorText = 'Enter a valid amount.');
      return;
    }
    if (amount != null && amount <= 0) {
      setState(() => _errorText = 'Amount must be greater than 0.');
      return;
    }
    if (amount != null && amount > widget.availableBalance) {
      setState(() => _errorText = 'Amount exceeds available balance.');
      return;
    }

    setState(() {
      _submitting = true;
      _errorText = null;
    });

    try {
      await widget.onSubmit(amount);
      if (!mounted) return;
      Navigator.of(context).pop(true);
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _outcomeUnknown = isUnknownMutationOutcome(e);
        _errorText = _outcomeUnknown
            ? 'We couldn’t confirm that this went through. Check your payouts before trying again.'
            : safeUserMessage(e);
      });
    }
  }

  Future<void> _refreshAndCheck() async {
    if (_checkingOutcome) return;
    final String raw = _amountController.text.trim();
    final double? amount = raw.isEmpty ? null : double.tryParse(raw);
    setState(() => _checkingOutcome = true);
    try {
      final bool found = await widget.onCheckOutcome(amount);
      if (!mounted) return;
      if (found) {
        Navigator.of(context).pop(true);
      } else {
        setState(() {
          _outcomeUnknown = false;
          _errorText =
              'No matching payout request was found. You can try again.';
        });
      }
    } catch (_) {
      if (!mounted) return;
      setState(
        () => _errorText = 'Could not refresh payouts. Try checking again.',
      );
    } finally {
      if (mounted) setState(() => _checkingOutcome = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final ColorScheme scheme = Theme.of(context).colorScheme;
    final OutlineInputBorder sheetBorder = OutlineInputBorder(
      borderRadius: BorderRadius.circular(14),
      borderSide: BorderSide(
        color: scheme.outlineVariant.withValues(alpha: 0.6),
        width: 0.8,
      ),
    );

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.only(
          left: 20,
          right: 20,
          top: 16,
          bottom: MediaQuery.of(context).viewInsets.bottom + 20,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Center(
              child: Container(
                width: 40,
                height: 4,
                margin: const EdgeInsets.only(bottom: 16),
                decoration: BoxDecoration(
                  color: scheme.outlineVariant,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
            ),
            Text(
              'Request Payout',
              style: AppThemes.poppins(
                context,
                fontSize: 17,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              'Leave the amount blank to withdraw your full available balance. Your saved payout account is used automatically.',
              style: AppThemes.poppins(
                context,
                fontSize: 11.5,
                color: scheme.onSurface.withValues(alpha: 0.55),
                fontWeight: FontWeight.w500,
              ).copyWith(height: 1.4),
            ),
            const SizedBox(height: 18),
            TextField(
              controller: _amountController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              inputFormatters: <TextInputFormatter>[
                FilteringTextInputFormatter.allow(RegExp(r'[0-9.]')),
              ],
              decoration: InputDecoration(
                border: sheetBorder,
                enabledBorder: sheetBorder,
                focusedBorder: sheetBorder.copyWith(
                  borderSide: BorderSide(
                    color: scheme.primary.withValues(alpha: 0.65),
                    width: 1.0,
                  ),
                ),
                filled: true,
                fillColor: scheme.surfaceContainerHighest.withValues(
                  alpha: 0.3,
                ),
                labelText: 'Withdrawal amount (optional)',
                labelStyle: const TextStyle(fontSize: 12),
                prefixIcon: Icon(
                  Icons.payments_rounded,
                  color: scheme.primary,
                  size: 20,
                ),
                helperText: 'Available: ${widget.availableBalanceLabel}',
              ),
              style: const TextStyle(fontSize: 13),
              onChanged: (_) {
                if (_errorText != null) {
                  setState(() => _errorText = null);
                }
              },
            ),
            if (_errorText != null) ...<Widget>[
              const SizedBox(height: 10),
              Text(
                _errorText!,
                style: AppThemes.poppins(
                  context,
                  fontSize: 12,
                  color: scheme.error,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
            if (_outcomeUnknown)
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: _checkingOutcome ? null : _refreshAndCheck,
                  icon: _checkingOutcome
                      ? const SizedBox.square(
                          dimension: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.refresh_rounded),
                  label: const Text('Refresh and check'),
                ),
              ),
            const SizedBox(height: 16),
            SizedBox(
              width: double.infinity,
              child: ElevatedButton.icon(
                onPressed: _submitting ? null : _submit,
                style: ElevatedButton.styleFrom(
                  backgroundColor: scheme.primary,
                  foregroundColor: scheme.onPrimary,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(14),
                  ),
                ),
                icon: _submitting
                    ? SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: scheme.onPrimary,
                        ),
                      )
                    : const Icon(Icons.check_rounded),
                label: Text(_submitting ? 'Submitting...' : 'Submit Request'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
