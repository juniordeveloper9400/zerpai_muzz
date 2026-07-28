import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zerpai_erp/modules/sales/delivery_challans/data/models/delivery_challan_model.dart';
import 'package:zerpai_erp/modules/sales/delivery_challans/data/models/challan_row.dart';
import 'package:zerpai_erp/modules/sales/delivery_challans/providers/delivery_challans_provider.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:intl/intl.dart';
import 'package:go_router/go_router.dart';
import 'package:zerpai_erp/core/theme/app_theme.dart';
import 'package:zerpai_erp/shared/utils/org_scope_resolver.dart';
import 'package:zerpai_erp/core/routing/app_routes.dart';
import 'package:zerpai_erp/shared/widgets/tables/table_header_menu.dart';
import 'package:zerpai_erp/shared/widgets/inputs/custom_text_field.dart';
import 'package:zerpai_erp/shared/widgets/inputs/dropdown_input.dart';
import 'package:zerpai_erp/shared/widgets/dialogs/zerpai_confirmation_dialog.dart';
import 'package:zerpai_erp/shared/models/column_config.dart';
import 'package:zerpai_erp/shared/widgets/tables/column_customizer.dart';
import 'package:zerpai_erp/shared/widgets/inputs/favorite_filter_dropdown.dart';
import 'package:zerpai_erp/shared/utils/zerpai_toast.dart';
import 'package:zerpai_erp/shared/widgets/skeleton.dart';
import 'package:zerpai_erp/shared/widgets/dialogs/export_records_dialog.dart';
import 'package:zerpai_erp/modules/sales/delivery_challans/presentation/widgets/delivery_challan_preferences_panel.dart';

/// View filters for the delivery challan list, shown by the shared
/// [FavoriteFilterDropdown] in the header.
/// Values mirror the `delivery_challans_status_check` constraint, so a filter
/// always maps to a status a row can actually hold.
const _dcFilterOptions = <FavoriteFilterOption>[
  FavoriteFilterOption(label: 'All', value: 'All'),
  FavoriteFilterOption(label: 'Draft', value: 'Draft'),
  FavoriteFilterOption(label: 'Open', value: 'Open'),
  FavoriteFilterOption(label: 'Dispatched', value: 'Dispatched'),
  FavoriteFilterOption(label: 'Delivered', value: 'Delivered'),
  FavoriteFilterOption(label: 'Returned', value: 'Returned'),
  FavoriteFilterOption(
    label: 'Partially Invoiced',
    value: 'Partially Invoiced',
  ),
  FavoriteFilterOption(label: 'Invoiced', value: 'Invoiced'),
  FavoriteFilterOption(label: 'Cancelled', value: 'Cancelled'),
];

class DeliveryChallansReportPage extends ConsumerStatefulWidget {
  const DeliveryChallansReportPage({super.key});

  @override
  ConsumerState<DeliveryChallansReportPage> createState() =>
      _DeliveryChallansReportPageState();
}

class _DeliveryChallansReportPageState
    extends ConsumerState<DeliveryChallansReportPage> {
  /// Challans for the active entity, from `delivery_challans`.
  List<ChallanRow> get _allChallans =>
      (ref.watch(deliveryChallansProvider).valueOrNull ?? const [])
          .map(ChallanRow.new)
          .toList();

  // Selection state
  final Set<String> _selectedIds = {};

  // Columns config
  late List<ColumnConfig> _columns;

  // View/Filter menu state — the shared FavoriteFilterDropdown owns the
  // favorites persistence and the menu UI; we just track the active option.
  FavoriteFilterOption _activeOption = _dcFilterOptions.first;
  String get _selectedView => _activeOption.value;

  // Width mapping
  late Map<String, double> _colWidths;
  bool _columnsResized = false;
  Map<String, double>? _backupColWidths;

  // Sorting
  bool _sortAscending = false; // Descending by default (newest first)
  String _sortByField = 'date';
  bool _wrapText = false;

  // Search
  bool _showSearchRow = false;
  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';

  // Preferences panel ("..." menu -> Preferences). Which tab is open comes from
  // the `prefs` query param; these hold the drafted values.
  final TextEditingController _prefTermsController = TextEditingController();
  final TextEditingController _prefNotesController = TextEditingController();

  // Scroll
  final ScrollController _verticalScrollController = ScrollController();
  final ScrollController _horizontalScrollController = ScrollController();

  // Hover row tracking
  String? _hoveredRowId;

  // India formatting
  final NumberFormat _currencyFormat = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 2,
  );

  @override
  void initState() {
    super.initState();
    _colWidths = {
      'sliders_column': 50,
      'date': 110,
      'location': 220,
      'challan_no': 160,
      'reference': 160,
      'customer_name': 160,
      'status': 110,
      'invoice_status': 160,
      'amount': 130,
      'actions': 50,
    };
    _columns = [
      ColumnConfig(
        id: 'date',
        label: 'DATE',
        isVisible: true,
        orderIndex: 0,
        isLocked: true,
      ),
      ColumnConfig(
        id: 'location',
        label: 'LOCATION',
        isVisible: true,
        orderIndex: 1,
      ),
      ColumnConfig(
        id: 'challan_no',
        label: 'DELIVERY CHALLAN#',
        isVisible: true,
        orderIndex: 2,
        isLocked: true,
      ),
      ColumnConfig(
        id: 'reference',
        label: 'REFERENCE NUMBER',
        isVisible: true,
        orderIndex: 3,
      ),
      ColumnConfig(
        id: 'customer_name',
        label: 'CUSTOMER NAME',
        isVisible: true,
        orderIndex: 4,
        isLocked: true,
      ),
      ColumnConfig(
        id: 'status',
        label: 'STATUS',
        isVisible: true,
        orderIndex: 5,
      ),
      ColumnConfig(
        id: 'invoice_status',
        label: 'INVOICE STATUS',
        isVisible: true,
        orderIndex: 6,
      ),
      ColumnConfig(
        id: 'amount',
        label: 'AMOUNT',
        isVisible: true,
        orderIndex: 7,
        isLocked: true,
      ),
    ];
  }

  @override
  void dispose() {
    _searchController.dispose();
    _prefTermsController.dispose();
    _prefNotesController.dispose();
    _verticalScrollController.dispose();
    _horizontalScrollController.dispose();
    super.dispose();
  }

  /// The panel lives in the URL (`?prefs=preferences|fields`) so refresh, back,
  /// and direct links restore it — same approach as the `?challanId=` overlay.
  void _openPreferences(DeliveryChallanPreferencesTab tab) {
    final state = GoRouterState.of(context);
    context.goNamed(
      state.name ?? AppRoutes.salesDeliveryChallans,
      pathParameters: state.pathParameters,
      queryParameters: {
        ...state.uri.queryParameters,
        'prefs': deliveryChallanPreferencesTabToParam(tab),
      },
    );
  }

  void _closePreferences() {
    final state = GoRouterState.of(context);
    final updatedParams = Map<String, String>.from(state.uri.queryParameters)
      ..remove('prefs');
    context.goNamed(
      state.name ?? AppRoutes.salesDeliveryChallans,
      pathParameters: state.pathParameters,
      queryParameters: updatedParams,
    );
  }

  /// Rows currently selected, resolved back to their records. Uses `read` —
  /// this runs from callbacks, where `watch` is not allowed.
  List<ChallanRow> get _selectedRows =>
      (ref.read(deliveryChallansProvider).valueOrNull ?? const [])
          .map(ChallanRow.new)
          .where((c) => _selectedIds.contains(c.challanNumber))
          .toList();

  Future<void> _bulkUpdateStatus(String status) async {
    final api = ref.read(deliveryChallanApiServiceProvider);
    final rows = _selectedRows;
    try {
      for (final row in rows) {
        final id = row.source.id;
        if (id == null) continue;
        await api.updateStatus(id, status.toLowerCase());
      }
      ref.invalidate(deliveryChallansProvider);
      if (!mounted) return;
      setState(() => _selectedIds.clear());
      ZerpaiToast.success(context, 'Status updated for ${rows.length} challans');
    } catch (e) {
      if (!mounted) return;
      ZerpaiToast.error(context, 'Failed to update status: $e');
    }
  }

  Future<void> _bulkDelete() async {
    final api = ref.read(deliveryChallanApiServiceProvider);
    final rows = _selectedRows;
    try {
      for (final row in rows) {
        final id = row.source.id;
        if (id == null) continue;
        await api.deleteChallan(id);
      }
      ref.invalidate(deliveryChallansProvider);
      if (!mounted) return;
      setState(() => _selectedIds.clear());
      ZerpaiToast.success(context, 'Deleted ${rows.length} challans');
    } catch (e) {
      if (!mounted) return;
      ZerpaiToast.error(context, 'Failed to delete: $e');
    }
  }

  Future<void> _showExportDialog() async {
    final request = await showExportRecordsDialog(
      context,
      moduleLabel: 'Delivery Challans',
    );
    if (!mounted || request == null) return;

    // Delivery challans have no backing table or export endpoint yet, so the
    // chosen options are collected but nothing is written.
    ZerpaiToast.info(
      context,
      'Export is not available yet for delivery challans',
    );
  }

  void _savePreferences() {
    // Delivery challans have no backing table yet, so these defaults live for
    // the session only. See the panel's callers before wiring persistence.
    _closePreferences();
    ZerpaiToast.success(context, 'Preferences saved');
  }

  DateTime _parseDate(String dateStr) {
    try {
      return DateFormat('dd-MM-yyyy').parse(dateStr);
    } catch (_) {
      return DateTime(1970);
    }
  }

  List<ChallanRow> _getFilteredAndSortedChallans() {
    // 1. Filter by View. Each option maps to a real `status` value; 'All' keeps
    // everything.
    List<ChallanRow> results = List.from(_allChallans);
    if (_selectedView != 'All') {
      final wanted = _selectedView.toUpperCase();
      results = results.where((c) => c.status == wanted).toList();
    }

    // 2. Filter by Search Query
    if (_searchQuery.isNotEmpty) {
      final query = _searchQuery.toLowerCase();
      results = results.where((c) {
        return c.customerName.toLowerCase().contains(query) ||
            c.challanNumber.toLowerCase().contains(query) ||
            c.referenceNumber.toLowerCase().contains(query) ||
            c.invoiceStatus.toLowerCase().contains(query) ||
            c.location.toLowerCase().contains(query);
      }).toList();
    }

    // 3. Sort
    results.sort((a, b) {
      int comparison = 0;
      switch (_sortByField) {
        case 'date':
          comparison = _parseDate(a.date).compareTo(_parseDate(b.date));
          break;
        case 'challan_no':
          comparison = a.challanNumber.compareTo(b.challanNumber);
          break;
        case 'reference':
          comparison = a.referenceNumber.compareTo(b.referenceNumber);
          break;
        case 'customer_name':
          comparison = a.customerName.toLowerCase().compareTo(b.customerName.toLowerCase());
          break;
        case 'invoice_status':
          comparison = a.invoiceStatus.compareTo(b.invoiceStatus);
          break;
        case 'status':
          comparison = a.status.compareTo(b.status);
          break;
        case 'amount':
          comparison = a.amount.compareTo(b.amount);
          break;
        default:
          comparison = _parseDate(a.date).compareTo(_parseDate(b.date));
      }
      return _sortAscending ? comparison : -comparison;
    });

    return results;
  }



  Widget _buildListMessage(String message, {VoidCallback? onRetry}) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            message,
            style: const TextStyle(
              fontSize: 13,
              color: AppTheme.textSecondary,
              fontFamily: 'Inter',
            ),
          ),
          if (onRetry != null) ...[
            const SizedBox(height: 12),
            TextButton(onPressed: onRetry, child: const Text('Retry')),
          ],
        ],
      ),
    );
  }

  /// Opens the overview for a challan. [challanId] is the record id, so the
  /// overview can load it straight from the API.
  void _selectChallan(String challanId) {
    final state = GoRouterState.of(context);
    context.goNamed(
      AppRoutes.salesDeliveryChallansDetail,
      pathParameters: {
        ...state.pathParameters,
        'id': challanId,
      },
    );
  }

  void _deselectChallan() {
    final state = GoRouterState.of(context);
    final updatedParams = Map<String, String>.from(state.uri.queryParameters);
    updatedParams.remove('challanId');
    context.goNamed(
      state.name ?? AppRoutes.salesDeliveryChallans,
      pathParameters: state.pathParameters,
      queryParameters: updatedParams,
    );
  }

  @override
  Widget build(BuildContext context) {
    final orgId = resolveOrgSystemId(context);
    final state = GoRouterState.of(context);
    final selectedChallanId = state.uri.queryParameters['challanId'];
    final prefsTab = deliveryChallanPreferencesTabFromParam(
      state.uri.queryParameters['prefs'],
    );

    ChallanRow? selectedChallan;
    if (selectedChallanId != null) {
      try {
        selectedChallan = _allChallans.firstWhere(
          (c) => c.challanNumber == selectedChallanId,
        );
      } catch (_) {}
    }

    final visibleChallans = _getFilteredAndSortedChallans();
    final allVisibleSelected =
        visibleChallans.isNotEmpty &&
        visibleChallans.every((c) => _selectedIds.contains(c.challanNumber));

    final scaffoldBody = Stack(
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(context, orgId),
            if (_showSearchRow) _buildSearchFilterToolbar(),
            Expanded(
              // Measure the pane so the table can stretch to fill it instead of
              // leaving empty space on the right.
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final challansAsync = ref.watch(deliveryChallansProvider);
                  if (challansAsync.isLoading) {
                    return const SalesOrderTableSkeleton();
                  }
                  if (challansAsync.hasError) {
                    return _buildListMessage(
                      'Unable to load delivery challans',
                      onRetry: () => ref.invalidate(deliveryChallansProvider),
                    );
                  }
                  if (visibleChallans.isEmpty) {
                    return _buildListMessage(
                      _searchQuery.isNotEmpty || _selectedView != 'All'
                          ? 'No delivery challans match this filter'
                          : 'No delivery challans yet',
                    );
                  }
                  return Scrollbar(
                    controller: _verticalScrollController,
                    thumbVisibility: true,
                    child: SingleChildScrollView(
                      controller: _verticalScrollController,
                      scrollDirection: Axis.vertical,
                      child: Scrollbar(
                        controller: _horizontalScrollController,
                        thumbVisibility: true,
                        child: SingleChildScrollView(
                          controller: _horizontalScrollController,
                          scrollDirection: Axis.horizontal,
                          child: _buildTable(
                            visibleChallans,
                            allVisibleSelected,
                            constraints.maxWidth,
                          ),
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
        if (selectedChallan != null) _buildDetailsOverlay(selectedChallan),
        if (prefsTab != null)
          DeliveryChallanPreferencesPanel(
            tab: prefsTab,
            termsController: _prefTermsController,
            notesController: _prefNotesController,
            onTabChanged: _openPreferences,
            onClose: _closePreferences,
            onSave: _savePreferences,
            onNewField: () => ZerpaiToast.error(
              context,
              'Custom fields are not available in your current plan',
            ),
          ),
      ],
    );

    return Scaffold(
      backgroundColor: Colors.white,
      body: CallbackShortcuts(
        bindings: <ShortcutActivator, VoidCallback>{
          if (_selectedIds.isNotEmpty)
            const SingleActivator(LogicalKeyboardKey.escape): () {
              setState(() {
                _selectedIds.clear();
              });
            },
        },
        child: Focus(autofocus: true, child: scaffoldBody),
      ),
    );
  }

  Widget _buildHeader(BuildContext context, String orgId) {
    if (_selectedIds.isNotEmpty) {
      return Container(
        height: 60,
        padding: const EdgeInsets.symmetric(horizontal: 24),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(
            bottom: BorderSide(color: AppTheme.borderColor, width: 1),
          ),
        ),
        child: Row(
          children: [
            OutlinedButton(
              onPressed: () async {
                final result = await showDialog<String>(
                  context: context,
                  builder: (context) => _BulkUpdateStatusDialog(
                    selectedCount: _selectedIds.length,
                  ),
                );
                if (result != null) {
                  await _bulkUpdateStatus(result);
                }
              },
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: AppTheme.borderColor),
                backgroundColor: Colors.white,
                foregroundColor: AppTheme.textPrimary,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                minimumSize: const Size(0, 32),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
              ),
              child: const Text(
                'Bulk Update Status',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: AppTheme.textPrimary,
                  fontFamily: 'Inter',
                ),
              ),
            ),
            const SizedBox(width: 8),
            OutlinedButton(
              onPressed: () async {
                final confirmed = await showZerpaiConfirmationDialog(
                  context,
                  title: 'Delete Delivery Challans',
                  message: 'Are you sure you want to delete the selected delivery challans? This action cannot be undone.',
                  confirmLabel: 'Delete',
                  cancelLabel: 'Cancel',
                  variant: ZerpaiConfirmationVariant.danger,
                );
                if (confirmed) {
                  await _bulkDelete();
                }
              },
              style: OutlinedButton.styleFrom(
                side: const BorderSide(color: AppTheme.borderColor),
                backgroundColor: Colors.white,
                foregroundColor: AppTheme.textPrimary,
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                minimumSize: const Size(0, 32),
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
              ),
              child: const Text(
                'Delete',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: AppTheme.textPrimary,
                  fontFamily: 'Inter',
                ),
              ),
            ),
            const SizedBox(width: 16),
            Container(width: 1, height: 20, color: AppTheme.borderColor),
            const SizedBox(width: 16),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${_selectedIds.length}',
                style: const TextStyle(
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.primaryBlue,
                  fontFamily: 'Inter',
                ),
              ),
            ),
            const SizedBox(width: 6),
            const Text(
              'Selected',
              style: TextStyle(
                fontSize: 12,
                color: AppTheme.textSecondary,
                fontFamily: 'Inter',
              ),
            ),
            const Spacer(),
            InkWell(
              onTap: () => setState(() => _selectedIds.clear()),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Esc',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppTheme.textSecondary,
                      fontFamily: 'Inter',
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(Icons.close, color: AppTheme.errorRed, size: 16),
                ],
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          bottom: BorderSide(color: AppTheme.borderColor, width: 1),
        ),
      ),
      child: Row(
        children: [
          FavoriteFilterDropdown(
            moduleName: 'delivery_challans',
            options: _dcFilterOptions,
            selectedOption: _activeOption,
            showChevron: true,
            onChanged: (opt) => setState(() => _activeOption = opt),
          ),
          const Spacer(),
          // + New button
          ElevatedButton(
            onPressed: () {
              context.go('/$orgId${AppRoutes.salesDeliveryChallansCreate}');
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: const Color(0xFF21B376),
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              minimumSize: const Size(0, 36),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
              elevation: 0,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: const [
                Icon(LucideIcons.plus, size: 16, color: Colors.white),
                SizedBox(width: 6),
                Text(
                  'New',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                    fontFamily: 'Inter',
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          // Three dot menu button
          MenuAnchor(
            style: MenuStyle(
              backgroundColor: const WidgetStatePropertyAll(Colors.white),
              surfaceTintColor: const WidgetStatePropertyAll(Colors.white),
              elevation: const WidgetStatePropertyAll(8),
              // Inset so each item's hover box floats with rounded corners.
              padding: const WidgetStatePropertyAll(EdgeInsets.all(6)),
              shape: WidgetStatePropertyAll(
                RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                  side: const BorderSide(color: AppTheme.borderColor),
                ),
              ),
            ),
            menuChildren: [
              () {
                bool isHovered = false;
                return StatefulBuilder(
                  builder: (context, menuSetState) {
                    return FocusableActionDetector(
                      onShowHoverHighlight: (val) => menuSetState(() => isHovered = val),
                      child: SubmenuButton(
                        style: MenuItemButton.styleFrom(
                          backgroundColor: isHovered ? AppTheme.primaryBlue : Colors.white,
                          foregroundColor: isHovered ? Colors.white : AppTheme.textPrimary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        menuStyle: MenuStyle(
                          backgroundColor:
                              const WidgetStatePropertyAll(Colors.white),
                          surfaceTintColor:
                              const WidgetStatePropertyAll(Colors.white),
                          elevation: const WidgetStatePropertyAll(8),
                          padding: const WidgetStatePropertyAll(
                            EdgeInsets.all(6),
                          ),
                          shape: WidgetStatePropertyAll(
                            RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(8),
                              side: const BorderSide(color: AppTheme.borderColor),
                            ),
                          ),
                        ),
                        menuChildren: [
                          _buildSortMenuItem('Date', 'date'),
                          _buildSortMenuItem('Delivery Challan#', 'challan_no'),
                          _buildSortMenuItem('Customer Name', 'customer_name'),
                          _buildSortMenuItem('Amount', 'amount'),
                        ],
                        child: Row(
                          children: [
                            Icon(
                              LucideIcons.arrowUpDown,
                              size: 16,
                              color: isHovered ? Colors.white : AppTheme.primaryBlue,
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Text(
                                'Sort by',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  color: isHovered ? Colors.white : AppTheme.textPrimary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              }(),
              const Divider(height: 1, color: AppTheme.borderColor),
              () {
                bool isHovered = false;
                return StatefulBuilder(
                  builder: (context, menuSetState) {
                    return FocusableActionDetector(
                      onShowHoverHighlight: (val) => menuSetState(() => isHovered = val),
                      child: MenuItemButton(
                        onPressed: _showExportDialog,
                        style: MenuItemButton.styleFrom(
                          backgroundColor: isHovered ? AppTheme.primaryBlue : Colors.white,
                          foregroundColor: isHovered ? Colors.white : AppTheme.textPrimary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              LucideIcons.upload,
                              size: 16,
                              color: isHovered ? Colors.white : AppTheme.primaryBlue,
                            ),
                            const SizedBox(width: 12),
                            Text(
                              'Export Delivery Challans',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: isHovered ? Colors.white : AppTheme.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              }(),
              () {
                bool isHovered = false;
                return StatefulBuilder(
                  builder: (context, menuSetState) {
                    return FocusableActionDetector(
                      onShowHoverHighlight: (val) => menuSetState(() => isHovered = val),
                      child: MenuItemButton(
                        onPressed: () => _openPreferences(
                          DeliveryChallanPreferencesTab.preferences,
                        ),
                        style: MenuItemButton.styleFrom(
                          backgroundColor: isHovered ? AppTheme.primaryBlue : Colors.white,
                          foregroundColor: isHovered ? Colors.white : AppTheme.textPrimary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              LucideIcons.settings,
                              size: 16,
                              color: isHovered ? Colors.white : AppTheme.primaryBlue,
                            ),
                            const SizedBox(width: 12),
                            Text(
                              'Preferences',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: isHovered ? Colors.white : AppTheme.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              }(),
              () {
                bool isHovered = false;
                return StatefulBuilder(
                  builder: (context, menuSetState) {
                    return FocusableActionDetector(
                      onShowHoverHighlight: (val) => menuSetState(() => isHovered = val),
                      child: MenuItemButton(
                        onPressed: () {
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Custom Fields configuration is locked for demo.')),
                          );
                        },
                        style: MenuItemButton.styleFrom(
                          backgroundColor: isHovered ? AppTheme.primaryBlue : Colors.white,
                          foregroundColor: isHovered ? Colors.white : AppTheme.textPrimary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              LucideIcons.layout,
                              size: 16,
                              color: isHovered ? Colors.white : AppTheme.primaryBlue,
                            ),
                            const SizedBox(width: 12),
                            Text(
                              'Manage Custom Fields',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: isHovered ? Colors.white : AppTheme.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              }(),
              const Divider(height: 1, color: AppTheme.borderColor),
              () {
                bool isHovered = false;
                return StatefulBuilder(
                  builder: (context, menuSetState) {
                    return FocusableActionDetector(
                      onShowHoverHighlight: (val) => menuSetState(() => isHovered = val),
                      child: MenuItemButton(
                        onPressed: () {
                          setState(() {
                            _searchQuery = '';
                            _searchController.clear();
                            _showSearchRow = false;
                          });
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('List refreshed.')),
                          );
                        },
                        style: MenuItemButton.styleFrom(
                          backgroundColor: isHovered ? AppTheme.primaryBlue : Colors.white,
                          foregroundColor: isHovered ? Colors.white : AppTheme.textPrimary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              LucideIcons.refreshCw,
                              size: 16,
                              color: isHovered ? Colors.white : AppTheme.primaryBlue,
                            ),
                            const SizedBox(width: 12),
                            Text(
                              'Refresh List',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: isHovered ? Colors.white : AppTheme.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              }(),
              () {
                bool isHovered = false;
                return StatefulBuilder(
                  builder: (context, menuSetState) {
                    return FocusableActionDetector(
                      onShowHoverHighlight: (val) => menuSetState(() => isHovered = val),
                      child: MenuItemButton(
                        onPressed: () {
                          setState(() {
                            _colWidths = {
                              'sliders_column': 50,
                              'date': 110,
                              'location': 220,
                              'challan_no': 160,
                              'reference': 160,
                              'customer_name': 160,
                              'status': 110,
                              'invoice_status': 160,
                              'amount': 130,
                              'actions': 50,
                            };
                            _columnsResized = false;
                          });
                          ScaffoldMessenger.of(context).showSnackBar(
                            const SnackBar(content: Text('Column widths reset.')),
                          );
                        },
                        style: MenuItemButton.styleFrom(
                          backgroundColor: isHovered ? AppTheme.primaryBlue : Colors.white,
                          foregroundColor: isHovered ? Colors.white : AppTheme.textPrimary,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(6),
                          ),
                        ),
                        child: Row(
                          children: [
                            Icon(
                              LucideIcons.undo,
                              size: 16,
                              color: isHovered ? Colors.white : AppTheme.primaryBlue,
                            ),
                            const SizedBox(width: 12),
                            Text(
                              'Reset Column Width',
                              style: TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w500,
                                color: isHovered ? Colors.white : AppTheme.textPrimary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                );
              }(),
            ],
            builder: (context, controller, child) {
              return () {
                bool isHovered = false;
                return StatefulBuilder(
                  builder: (context, menuSetState) {
                    final isActive = isHovered || controller.isOpen;
                    return Container(
                      width: 32,
                      height: 32,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        border: Border.all(
                          color: isActive ? AppTheme.primaryBlue : AppTheme.borderColor,
                        ),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: InkWell(
                        onHover: (val) => menuSetState(() => isHovered = val),
                        onTap: () => controller.isOpen ? controller.close() : controller.open(),
                        borderRadius: BorderRadius.circular(4),
                        child: Center(
                          child: Icon(
                            Icons.more_horiz,
                            size: 18,
                            color: isActive ? AppTheme.primaryBlue : AppTheme.textSecondary,
                          ),
                        ),
                      ),
                    );
                  },
                );
              }();
            },
          ),
        ],
      ),
    );
  }

  Widget _buildSortMenuItem(String label, String fieldId) {
    final isSelected = _sortByField == fieldId;
    bool isHovered = false;
    return StatefulBuilder(
      builder: (context, menuSetState) {
        final bg = isHovered 
            ? AppTheme.primaryBlue 
            : (isSelected ? const Color(0xFFEFF6FF) : Colors.white);
        final fg = isHovered 
            ? Colors.white 
            : (isSelected ? AppTheme.primaryBlue : AppTheme.textPrimary);
        final arrowColor = isHovered 
            ? Colors.white 
            : AppTheme.primaryBlue;
        return FocusableActionDetector(
          onShowHoverHighlight: (val) => menuSetState(() => isHovered = val),
          child: MenuItemButton(
            style: MenuItemButton.styleFrom(
              backgroundColor: bg,
              foregroundColor: fg,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(6),
              ),
            ),
            onPressed: () {
              setState(() {
                if (_sortByField == fieldId) {
                  _sortAscending = !_sortAscending;
                } else {
                  _sortByField = fieldId;
                  _sortAscending = true;
                }
              });
            },
            child: Container(
              width: 140,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: fg,
                      ),
                    ),
                  ),
                  if (isSelected) ...[
                    const SizedBox(width: 8),
                    Icon(
                      _sortAscending ? LucideIcons.arrowUp : LucideIcons.arrowDown,
                      color: arrowColor,
                      size: 14,
                    ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildSearchFilterToolbar() {
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 24),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          bottom: BorderSide(color: AppTheme.borderColor, width: 1),
        ),
      ),
      child: Row(
        children: [
          Expanded(
            child: CustomTextField(
              controller: _searchController,
              height: 32,
              hintText: 'Search by Customer, Challan#, Reference, or Status...',
              onChanged: (val) {
                setState(() {
                  _searchQuery = val;
                });
              },
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            icon: const Icon(Icons.close, size: 16, color: AppTheme.textSecondary),
            onPressed: () {
              setState(() {
                _showSearchRow = false;
                _searchQuery = '';
                _searchController.clear();
              });
            },
            tooltip: 'Close Search',
          ),
        ],
      ),
    );
  }

  Widget _buildResizeBanner() {
    return Container(
      height: 48,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: const BoxDecoration(
        color: Color(0xFFEFF6FF), // Light blue background
        border: Border(
          bottom: BorderSide(color: Color(0xFFDBEAFE), width: 1),
        ),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.info,
            color: Color(0xFF1D4ED8), // Info blue
            size: 16,
          ),
          const SizedBox(width: 8),
          const Expanded(
            child: Text(
              'You have resized the columns. Would you like to save the changes?',
              style: TextStyle(
                fontSize: 13,
                color: Color(0xFF1E3A8A), // Dark blue text
                fontWeight: FontWeight.w500,
                fontFamily: 'Inter',
              ),
            ),
          ),
          // Save Button
          ElevatedButton(
            onPressed: () {
              setState(() {
                _columnsResized = false;
              });
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('Column widths saved successfully.')),
              );
            },
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.accentGreen,
              foregroundColor: Colors.white,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              minimumSize: const Size(0, 28),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
              elevation: 0,
            ),
            child: const Text(
              'Save',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: Colors.white,
                fontFamily: 'Inter',
              ),
            ),
          ),
          const SizedBox(width: 8),
          // Cancel Button
          OutlinedButton(
            onPressed: () {
              setState(() {
                if (_backupColWidths != null) {
                  _colWidths = Map<String, double>.from(_backupColWidths!);
                }
                _columnsResized = false;
              });
            },
            style: OutlinedButton.styleFrom(
              side: const BorderSide(color: Color(0xFFF59E0B)),
              backgroundColor: Colors.white,
              foregroundColor: const Color(0xFFF59E0B),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              minimumSize: const Size(0, 28),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
            ),
            child: const Text(
              'Cancel',
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: Color(0xFFF59E0B),
                fontFamily: 'Inter',
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTable(
    List<ChallanRow> visibleChallans,
    bool allVisibleSelected,
    double availableWidth,
  ) {
    final activeColumns = _columns.where((c) => c.isVisible).toList()
      ..sort((a, b) => a.orderIndex.compareTo(b.orderIndex));

    final fixed = _colWidths['sliders_column']! + _colWidths['actions']!;
    double dataTotal = 0;
    for (final col in activeColumns) {
      dataTotal += _colWidths[col.id] ?? 0;
    }
    final naturalTotal = fixed + dataTotal;

    // Stretch the data columns to fill the pane when there's room to spare.
    // Skip once the user has manually resized, so their widths are respected.
    final colWidths = Map<String, double>.from(_colWidths);
    double totalWidth = naturalTotal;
    if (!_columnsResized && dataTotal > 0 && naturalTotal < availableWidth) {
      final scale = (availableWidth - fixed) / dataTotal;
      for (final col in activeColumns) {
        colWidths[col.id] = (_colWidths[col.id] ?? 0) * scale;
      }
      totalWidth = availableWidth;
    }

    return Container(
      width: totalWidth,
      color: Colors.white,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (_columnsResized) _buildResizeBanner(),
          // Table Header
          Container(
            height: 42,
            decoration: const BoxDecoration(
              color: Color(0xFFF9FAFB),
              border: Border(
                bottom: BorderSide(color: Color(0xFFE5E7EB), width: 1),
              ),
            ),
            child: Row(
              children: [
                // Sliders/Customizer Column
                Container(
                  width: colWidths['sliders_column'],
                  alignment: Alignment.center,
                  child: ZTableHeaderMenu(
                    wrapText: _wrapText,
                    onWrapChange: (val) => setState(() => _wrapText = val),
                    onCustomize: () async {
                      await showDialog(
                        context: context,
                        builder: (context) => ColumnCustomizerDialog(
                          columns: _columns,
                          onSave: (updatedColumns) {
                            setState(() {
                              _columns = updatedColumns;
                            });
                            Navigator.pop(context);
                          },
                        ),
                      );
                    },
                  ),
                ),
                // Dynamic headers
                ...activeColumns.map((col) {
                  final isSortable = true;
                  final isSorted = _sortByField == col.id;

                  return _buildHeaderCell(
                    col: col,
                    isSortable: isSortable,
                    isSorted: isSorted,
                    width: colWidths[col.id] ?? 100,
                  );
                }),
                // Action Header (empty to match row alignment)
                SizedBox(width: colWidths['actions']),
              ],
            ),
          ),
          // Table Rows
          if (visibleChallans.isEmpty)
            Container(
              height: 200,
              alignment: Alignment.center,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: const [
                  Icon(LucideIcons.folderOpen, size: 48, color: Colors.grey),
                  SizedBox(height: 16),
                  Text(
                    'No delivery challans found.',
                    style: TextStyle(
                      fontSize: 14,
                      color: AppTheme.textSecondary,
                      fontWeight: FontWeight.w500,
                      fontFamily: 'Inter',
                    ),
                  ),
                ],
              ),
            )
          else
            ...visibleChallans.map(
              (challan) => _buildRow(challan, activeColumns, colWidths),
            ),
        ],
      ),
    );
  }

  Widget _buildHeaderCell({
    required ColumnConfig col,
    required bool isSortable,
    required bool isSorted,
    required double width,
  }) {
    final cell = Padding(
      padding: const EdgeInsets.only(left: 10, right: 14),
      child: Row(
        children: [
          Expanded(
            child: Text(
              col.label,
              textAlign: col.id == 'amount' ? TextAlign.right : TextAlign.left,
              overflow: _wrapText ? TextOverflow.clip : TextOverflow.ellipsis,
              maxLines: _wrapText ? null : 1,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: Color(0xFF4B5563),
                fontFamily: 'Inter',
              ),
            ),
          ),
        ],
      ),
    );

    return SizedBox(
      width: width,
      child: Stack(
        clipBehavior: Clip.none,
        children: [
          Positioned.fill(
            child: isSortable
                ? InkWell(
                    onTap: () {
                      setState(() {
                        if (_sortByField == col.id) {
                          _sortAscending = !_sortAscending;
                        } else {
                          _sortByField = col.id;
                          _sortAscending = true;
                        }
                      });
                    },
                    child: cell,
                  )
                : cell,
          ),
          Positioned(
            top: 0,
            bottom: 0,
            right: -6,
            width: 12,
            child: _ResizeHandle(
              onDrag: (delta) {
                setState(() {
                  if (!_columnsResized) {
                    _backupColWidths = Map<String, double>.from(_colWidths);
                    _columnsResized = true;
                  }
                  final currentWidth = _colWidths[col.id] ?? 100;
                  final newWidth = (currentWidth + delta).clamp(60.0, 600.0);
                  _colWidths[col.id] = newWidth;
                });
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRow(
    ChallanRow challan,
    List<ColumnConfig> activeCols,
    Map<String, double> colWidths,
  ) {
    final isSelected = _selectedIds.contains(challan.challanNumber);
    final isHovered = _hoveredRowId == challan.challanNumber;

    final rowColor = isSelected
        ? AppTheme.primaryBlue.withValues(alpha: 0.05)
        : (isHovered ? const Color(0xFFF9FAFB) : Colors.white);

    return MouseRegion(
      onEnter: (_) => setState(() => _hoveredRowId = challan.challanNumber),
      onExit: (_) => setState(() => _hoveredRowId = null),
      child: GestureDetector(
        onTap: () => _selectChallan(challan.id),
        child: Container(
          height: _wrapText ? null : 48,
          constraints: _wrapText ? const BoxConstraints(minHeight: 48) : null,
          decoration: BoxDecoration(
            color: rowColor,
            border: const Border(bottom: BorderSide(color: Color(0xFFF3F4F6), width: 1)),
          ),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Sliders Column Empty Cell
              SizedBox(width: colWidths['sliders_column']),
              // Dynamic Cells
              ...activeCols.map((col) {
                final width = colWidths[col.id] ?? 100;
                final isAmount = col.id == 'amount';
                return SizedBox(
                  width: width,
                  child: Align(
                    alignment: isAmount
                        ? (_wrapText ? Alignment.topRight : Alignment.centerRight)
                        : (_wrapText ? Alignment.topLeft : Alignment.centerLeft),
                    child: Padding(
                      padding: EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: _wrapText ? 12 : 0,
                      ),
                      child: _buildCellContent(challan, col.id),
                    ),
                  ),
                );
              }),
              // Actions column
              SizedBox(width: colWidths['actions']),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCellContent(ChallanRow c, String columnId) {
    switch (columnId) {
      case 'date':
        return Text(
          c.date,
          style: const TextStyle(fontSize: 13, color: AppTheme.textPrimary, fontFamily: 'Inter'),
          maxLines: _wrapText ? null : 1,
          overflow: _wrapText ? TextOverflow.clip : TextOverflow.ellipsis,
        );
      case 'location':
        return Text(
          c.location,
          style: const TextStyle(
            fontSize: 13,
            color: AppTheme.textPrimary,
            fontFamily: 'Inter',
          ),
          maxLines: _wrapText ? null : 1,
          overflow: _wrapText ? TextOverflow.clip : TextOverflow.ellipsis,
        );
      case 'challan_no':
        return Text(
          c.challanNumber,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppTheme.primaryBlue,
            fontFamily: 'Inter',
          ),
          maxLines: _wrapText ? null : 1,
          overflow: _wrapText ? TextOverflow.clip : TextOverflow.ellipsis,
        );
      case 'reference':
        return Text(
          c.referenceNumber.isEmpty ? '—' : c.referenceNumber,
          style: const TextStyle(fontSize: 13, color: AppTheme.textSecondary, fontFamily: 'Inter'),
          maxLines: _wrapText ? null : 1,
          overflow: _wrapText ? TextOverflow.clip : TextOverflow.ellipsis,
        );
      case 'customer_name':
        return Text(
          c.customerName,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: AppTheme.textPrimary,
            fontFamily: 'Inter',
          ),
          maxLines: _wrapText ? null : 1,
          overflow: _wrapText ? TextOverflow.clip : TextOverflow.ellipsis,
        );
      case 'status':
        return Text(
          c.status,
          style: TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: c.status == 'OPEN' ? const Color(0xFF3B7CFF) : AppTheme.textSecondary,
            fontFamily: 'Inter',
          ),
          maxLines: _wrapText ? null : 1,
          overflow: _wrapText ? TextOverflow.clip : TextOverflow.ellipsis,
        );
      case 'invoice_status':
        return Text(
          c.invoiceStatus,
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w500,
            color: Color(0xFF6B7280),
            fontFamily: 'Inter',
          ),
          maxLines: _wrapText ? null : 1,
          overflow: _wrapText ? TextOverflow.clip : TextOverflow.ellipsis,
        );
      case 'amount':
        return Text(
          _currencyFormat.format(c.amount),
          style: const TextStyle(
            fontSize: 13,
            fontWeight: FontWeight.w600,
            color: AppTheme.textPrimary,
            fontFamily: 'Inter',
          ),
          textAlign: TextAlign.right,
          maxLines: _wrapText ? null : 1,
          overflow: _wrapText ? TextOverflow.clip : TextOverflow.ellipsis,
        );
      default:
        return const Text('');
    }
  }



  Widget _buildDetailsOverlay(ChallanRow c) {
    return Positioned(
      top: 0,
      right: 0,
      bottom: 0,
      width: 480,
      child: Material(
        elevation: 16,
        color: Colors.white,
        child: Container(
          decoration: const BoxDecoration(
            border: Border(left: BorderSide(color: AppTheme.borderColor, width: 1)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Details Header
              _buildDetailsHeader(c),
              // Body
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _buildChallanTitleCard(c),
                      const SizedBox(height: 24),
                      _buildChallanMetaBlock(c),
                      const SizedBox(height: 24),
                      _buildChallanAmountSummaryBlock(c),
                      const SizedBox(height: 24),
                      _buildChallanItemsSection(c),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDetailsHeader(ChallanRow c) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      decoration: const BoxDecoration(
        color: Color(0xFFF9FAFB),
        border: Border(bottom: BorderSide(color: AppTheme.borderColor, width: 1)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Delivery Challan ${c.challanNumber}',
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w600,
                color: AppTheme.textPrimary,
                fontFamily: 'Inter',
              ),
            ),
          ),
          IconButton(
            icon: const Icon(LucideIcons.printer, size: 16, color: AppTheme.textSecondary),
            onPressed: () {},
            tooltip: 'Print',
          ),
          IconButton(
            icon: const Icon(LucideIcons.download, size: 16, color: AppTheme.textSecondary),
            onPressed: () {},
            tooltip: 'Download PDF',
          ),
          const SizedBox(width: 8),
          IconButton(
            icon: const Icon(Icons.close, size: 20, color: AppTheme.textSecondary),
            onPressed: _deselectChallan,
            tooltip: 'Close',
          ),
        ],
      ),
    );
  }

  Widget _buildChallanTitleCard(ChallanRow c) {
    Color bg;
    Color iconColor;
    Color titleColor;
    Color subtitleColor;
    IconData icon;
    String statusDesc;

    switch (c.status) {
      case 'DELIVERED':
        bg = const Color(0xFFECFDF5);
        iconColor = const Color(0xFF10B981);
        titleColor = const Color(0xFF065F46);
        subtitleColor = const Color(0xFF047857);
        icon = LucideIcons.checkCircle;
        statusDesc = 'Delivery completed successfully';
        break;
      case 'RETURNED':
        bg = const Color(0xFFFFFBEB);
        iconColor = const Color(0xFFF59E0B);
        titleColor = const Color(0xFF92400E);
        subtitleColor = const Color(0xFFB45309);
        icon = LucideIcons.alertTriangle;
        statusDesc = 'Items returned and logged';
        break;
      case 'DRAFT':
      default:
        bg = const Color(0xFFF3F4F6);
        iconColor = const Color(0xFF4B5563);
        titleColor = const Color(0xFF1F2937);
        subtitleColor = const Color(0xFF4B5563);
        icon = LucideIcons.fileText;
        statusDesc = 'Draft record pending action';
        break;
    }

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: bg,
        border: Border.all(color: iconColor.withValues(alpha: 0.3), width: 1),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        children: [
          Icon(icon, color: iconColor, size: 24),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  c.customerName,
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: titleColor,
                    fontFamily: 'Inter',
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  statusDesc,
                  style: TextStyle(
                    fontSize: 12,
                    color: subtitleColor,
                    fontFamily: 'Inter',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChallanMetaBlock(ChallanRow c) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'DELIVERY CHALLAN DETAILS',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: Color(0xFF6B7280),
            letterSpacing: 0.5,
            fontFamily: 'Inter',
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            border: Border.all(color: AppTheme.borderColor),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Column(
            children: [
              _buildMetaRow('Challan Date', c.date),
              const Divider(height: 20, color: AppTheme.borderColor),
              _buildMetaRow('Location Source', c.location),
              const Divider(height: 20, color: AppTheme.borderColor),
              _buildMetaRow('Challan Type', c.challanType),
              const Divider(height: 20, color: AppTheme.borderColor),
              _buildMetaRow('Warehouse Location', c.warehouseLocation),
              const Divider(height: 20, color: AppTheme.borderColor),
              _buildMetaRow('Price List', c.priceList),
              if (c.referenceNumber.isNotEmpty) ...[
                const Divider(height: 20, color: AppTheme.borderColor),
                _buildMetaRow('Reference #', c.referenceNumber),
              ],
              if (c.notes.isNotEmpty) ...[
                const Divider(height: 20, color: AppTheme.borderColor),
                _buildMetaRow('Notes', c.notes),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildMetaRow(String label, String value) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          flex: 2,
          child: Text(
            label,
            style: const TextStyle(fontSize: 12, color: AppTheme.textSecondary, fontFamily: 'Inter'),
          ),
        ),
        Expanded(
          flex: 3,
          child: Text(
            value,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w500,
              color: AppTheme.textPrimary,
              fontFamily: 'Inter',
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildChallanAmountSummaryBlock(ChallanRow c) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppTheme.bgLight,
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: AppTheme.borderColor),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Total Value',
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textPrimary,
                  fontFamily: 'Inter',
                ),
              ),
              Text(
                _currencyFormat.format(c.amount),
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                  fontFamily: 'Inter',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildChallanItemRow(DeliveryChallanItem item) {
    final tax = item.taxPercentage > 0
        ? '  |  Tax: ${item.taxPercentage.toStringAsFixed(0)}%'
        : '';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
      child: Row(
        children: [
          Expanded(
            flex: 3,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  item.productName ?? item.description ?? 'Item',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.textPrimary,
                    fontFamily: 'Inter',
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Qty: ${item.quantity.toStringAsFixed(2)}$tax',
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppTheme.textSecondary,
                    fontFamily: 'Inter',
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              _currencyFormat.format(item.lineTotal),
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppTheme.textPrimary,
                fontFamily: 'Inter',
              ),
              textAlign: TextAlign.right,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChallanItemsSection(ChallanRow c) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'ITEMS LIST',
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: Color(0xFF6B7280),
            letterSpacing: 0.5,
            fontFamily: 'Inter',
          ),
        ),
        const SizedBox(height: 12),
        Container(
          decoration: BoxDecoration(
            border: Border.all(color: AppTheme.borderColor),
            borderRadius: BorderRadius.circular(4),
          ),
          child: Column(
            children: [
              // Column titles
              Container(
                color: const Color(0xFFF9FAFB),
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                child: Row(
                  children: const [
                    Expanded(
                      flex: 3,
                      child: Text(
                        'Item & Qty',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppTheme.textSecondary, fontFamily: 'Inter'),
                      ),
                    ),
                    Expanded(
                      flex: 2,
                      child: Text(
                        'Total Value',
                        style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: AppTheme.textSecondary, fontFamily: 'Inter'),
                        textAlign: TextAlign.right,
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: AppTheme.borderColor),
              if (c.items.isEmpty)
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 12, vertical: 16),
                  child: Text(
                    'No items on this challan',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppTheme.textSecondary,
                      fontFamily: 'Inter',
                    ),
                  ),
                )
              else
                for (final item in c.items) _buildChallanItemRow(item),
            ],
          ),
        ),
      ],
    );
  }
}

class _BulkUpdateStatusDialog extends StatefulWidget {
  final int selectedCount;

  const _BulkUpdateStatusDialog({required this.selectedCount});

  @override
  State<_BulkUpdateStatusDialog> createState() => _BulkUpdateStatusDialogState();
}

class _BulkUpdateStatusDialogState extends State<_BulkUpdateStatusDialog> {
  String _selectedStatus = 'DELIVERED';

  @override
  Widget build(BuildContext context) {
    return Dialog(
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.white,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
      child: Container(
        width: 400,
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Bulk Update Status (${widget.selectedCount} items)',
              style: const TextStyle(
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: AppTheme.textPrimary,
                fontFamily: 'Inter',
              ),
            ),
            const SizedBox(height: 16),
            const Text(
              'Select the new status for all selected delivery challans:',
              style: TextStyle(
                fontSize: 13,
                color: AppTheme.textSecondary,
                fontFamily: 'Inter',
              ),
            ),
            const SizedBox(height: 16),
            FormDropdown<String>(
              value: _selectedStatus,
              items: const ['DELIVERED', 'RETURNED', 'DRAFT'],
              onChanged: (val) {
                if (val != null) {
                  setState(() {
                    _selectedStatus = val;
                  });
                }
              },
              displayStringForValue: (v) => v,
              height: 36,
              showSearch: false,
            ),
            const SizedBox(height: 24),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                OutlinedButton(
                  onPressed: () => Navigator.pop(context),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: AppTheme.borderLight),
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                  ),
                  child: const Text(
                    'Cancel',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w500,
                      color: AppTheme.textSecondary,
                      fontFamily: 'Inter',
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                ElevatedButton(
                  onPressed: () => Navigator.pop(context, _selectedStatus),
                  style: ElevatedButton.styleFrom(
                    backgroundColor: AppTheme.accentGreen,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
                    padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                    elevation: 0,
                  ),
                  child: const Text(
                    'Update',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                      fontFamily: 'Inter',
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _ResizeHandle extends StatefulWidget {
  final ValueChanged<double> onDrag;

  const _ResizeHandle({required this.onDrag});

  @override
  State<_ResizeHandle> createState() => _ResizeHandleState();
}

class _ResizeHandleState extends State<_ResizeHandle> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.resizeLeftRight,
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragUpdate: (details) => widget.onDrag(details.delta.dx),
        child: Container(
          width: 12,
          color: Colors.transparent,
          alignment: Alignment.center,
          child: Container(
            width: 2,
            height: 16,
            color: _isHovered ? const Color(0xFFD1D5DB) : Colors.transparent,
          ),
        ),
      ),
    );
  }
}
