import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:intl/intl.dart' hide TextDirection;
import 'package:go_router/go_router.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zerpai_erp/core/theme/app_theme.dart';
import 'package:zerpai_erp/shared/utils/indian_number_words.dart';
import 'package:zerpai_erp/shared/utils/org_scope_resolver.dart';
import 'package:zerpai_erp/core/routing/app_routes.dart';
import 'package:zerpai_erp/shared/widgets/tables/split_list_detail_layout.dart';
import 'package:zerpai_erp/shared/widgets/dialogs/zerpai_confirmation_dialog.dart';
import 'package:zerpai_erp/shared/widgets/inputs/dropdown_input.dart';
import 'package:zerpai_erp/app/providers/org_settings_provider.dart';
import 'package:zerpai_erp/core/models/org_settings_model.dart';
import 'package:file_picker/file_picker.dart';
import 'package:zerpai_erp/shared/utils/zerpai_toast.dart';
import 'package:zerpai_erp/shared/widgets/skeleton.dart';
import 'package:zerpai_erp/modules/sales/delivery_challans/data/models/challan_row.dart';
import 'package:zerpai_erp/modules/sales/delivery_challans/data/models/delivery_challan_model.dart';
import 'package:zerpai_erp/modules/sales/delivery_challans/providers/delivery_challans_provider.dart';

// ─── Model ───────────────────────────────────────────────────────────────────

class ChallanItemLine {
  final String name;
  final String description;
  final String hsn;
  final double qty;
  final String unit;
  final double rate;
  final double amount;

  const ChallanItemLine({
    required this.name,
    this.description = '',
    required this.hsn,
    required this.qty,
    this.unit = 'pcs',
    required this.rate,
    required this.amount,
  });
}

class MockComment {
  final String author;
  final String date;
  final String text;

  const MockComment({
    required this.author,
    required this.date,
    required this.text,
  });
}

class FilterItem {
  final String label;
  const FilterItem(this.label);
}

// ─── Page Widget ─────────────────────────────────────────────────────────────

class DeliveryChallansOverviewPage extends ConsumerStatefulWidget {
  const DeliveryChallansOverviewPage({super.key, this.challanId});

  /// Record id of the challan to pre-select, passed from the list route.
  final String? challanId;

  @override
  ConsumerState<DeliveryChallansOverviewPage> createState() =>
      _DeliveryChallansOverviewPageState();
}

class _DeliveryChallansOverviewPageState
    extends ConsumerState<DeliveryChallansOverviewPage> {
  /// Challans for the active entity, from `delivery_challans`.
  List<ChallanRow> get _challans =>
      (ref.watch(deliveryChallansProvider).valueOrNull ?? const [])
          .map(ChallanRow.new)
          .toList();

  /// Id of the row shown in the detail panel. Defaults to the routed challan,
  /// falling back to the first one loaded.
  String? _selectedId;

  ChallanRow? get _selectedChallanOrNull {
    final all = _challans;
    if (all.isEmpty) return null;
    final wanted = _selectedId ?? widget.challanId;
    return all.where((c) => c.id == wanted).firstOrNull ?? all.first;
  }

  /// Only call where the list is known to be non-empty.
  ChallanRow get _selectedChallan => _selectedChallanOrNull!;

  String _selectedFilter = 'All';

  // Controllers for dropdown menus
  final MenuController _filterMenuController = MenuController();
  final MenuController _pdfPrintMenuController = MenuController();
  final MenuController _rightMoreMenuController = MenuController();
  final MenuController _bulkMenuController = MenuController();
  final MenuController _leftMoreMenuController = MenuController();
  final MenuController _sortByMenuController = MenuController();
  final MenuController _customizeMenuController = MenuController();
  bool _isHoveringInvoice = false;

  // Attachment popover and storage state
  final LayerLink _attachmentLink = LayerLink();
  OverlayEntry? _attachmentOverlayEntry;
  bool _isAttachmentPopoverOpen = false;
  final Map<String, List<PlatformFile>> _challanAttachments = {};

  // Comments state variables
  bool _showCommentsPanel = false;
  final TextEditingController _commentController = TextEditingController();
  final Map<String, List<MockComment>> _challanComments = {};

  // Sort state
  String _sortField = 'Date';
  bool _sortAscending = false;

  final TextEditingController _searchController = TextEditingController();
  String _searchQuery = '';
  final Set<String> _starredValues = {'All', 'Open'};
  bool _favoritesExpanded = true;
  bool _defaultFiltersExpanded = true;

  // Row selection
  final Set<String> _checkedIds = {};
  String? _hoveredId;

  final List<FilterItem> _allFilters = [
    const FilterItem('All'),
    const FilterItem('Draft'),
    const FilterItem('Open'),
    const FilterItem('Delivered'),
    const FilterItem('Returned'),
  ];

  final NumberFormat _currencyFormat = NumberFormat.currency(
    locale: 'en_IN',
    symbol: '₹',
    decimalDigits: 2,
  );

  @override
  void initState() {
    super.initState();
    _challanComments['DC-00009'] = [
      const MockComment(
        author: 'zabnixprivatelimited',
        date: '21-04-2026 04:37 PM',
        text: 'Delivery Challan status reverted to Open',
      ),
      const MockComment(
        author: 'zabnixprivatelimited',
        date: '21-04-2026 04:36 PM',
        text: 'Delivery Challan marked as Delivered',
      ),
      const MockComment(
        author: 'zabnixprivatelimited',
        date: '21-04-2026 03:27 PM',
        text: 'Delivery Challan status reverted to Open',
      ),
      const MockComment(
        author: 'zabnixprivatelimited',
        date: '21-04-2026 02:05 PM',
        text: 'Delivery Challan marked as Delivered',
      ),
      const MockComment(
        author: 'zabnixprivatelimited',
        date: '21-04-2026 11:30 AM',
        text: 'Delivery Challan status reverted to Open',
      ),
      const MockComment(
        author: 'zabnixprivatelimited',
        date: '21-04-2026 11:15 AM',
        text: 'Delivery Challan created',
      ),
    ];
  }

  @override
  void dispose() {
    _attachmentOverlayEntry?.remove();
    _attachmentOverlayEntry = null;
    _commentController.dispose();
    super.dispose();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final state = GoRouterState.of(context);
    final challanId = state.uri.queryParameters['challanId'];
    if (challanId != null && challanId != _selectedId) {
      setState(() => _selectedId = challanId);
    }
  }

  void _selectChallan(ChallanRow c) {
    _closeAttachmentPopover();
    setState(() {
      _selectedId = c.id;
      _showCommentsPanel = false;
    });
    final state = GoRouterState.of(context);
    context.goNamed(
      state.name ?? AppRoutes.salesDeliveryChallans,
      pathParameters: state.pathParameters,
      queryParameters: {
        ...state.uri.queryParameters,
        'challanId': c.id,
      },
    );
  }

  /// Writes a new status for [row] and refreshes the list.
  Future<void> _updateStatus(ChallanRow row, String status) async {
    final id = row.source.id;
    if (id == null) return;
    try {
      await ref
          .read(deliveryChallanApiServiceProvider)
          .updateStatus(id, status);
      ref.invalidate(deliveryChallansProvider);
      if (!mounted) return;
      // Toast the display label, so 'approved' reads as "Open".
      final label = DeliveryChallan.statusLabelFor(status);
      ZerpaiToast.success(context, '${row.challanNumber} marked as $label');
    } catch (e) {
      if (!mounted) return;
      ZerpaiToast.error(context, 'Failed to update status: $e');
    }
  }

  /// Saves a copy of [row] as a new draft, taking the next number in the
  /// series so the clone doesn't collide with the original.
  Future<void> _cloneChallan(ChallanRow row) async {
    final api = ref.read(deliveryChallanApiServiceProvider);
    final source = row.source;
    try {
      final next = await api.getNextNumber();
      final clone = DeliveryChallan(
        customerId: source.customerId,
        warehouseId: source.warehouseId,
        challanNumber: (next['formatted'] ?? source.challanNumber).toString(),
        challanDate: DateTime.now(),
        challanType: source.challanType,
        referenceNumber: source.referenceNumber,
        priceListId: source.priceListId,
        placeOfSupply: source.placeOfSupply,
        customerNotes: source.customerNotes,
        termsConditions: source.termsConditions,
        subtotal: source.subtotal,
        taxTotal: source.taxTotal,
        adjustmentAmount: source.adjustmentAmount,
        grandTotal: source.grandTotal,
        status: 'draft',
        items: source.items,
      );
      final created = await api.createChallan(clone);
      ref.invalidate(deliveryChallansProvider);
      if (!mounted) return;
      setState(() => _selectedId = created.id);
      ZerpaiToast.success(
        context,
        'Cloned as ${created.challanNumber}',
      );
    } catch (e) {
      if (!mounted) return;
      ZerpaiToast.error(context, 'Failed to clone: $e');
    }
  }

  /// One row per distinct tax rate on the challan's lines, e.g. `GST18 (18%)`,
  /// summing the saved `tax_amount` for each.
  List<MapEntry<String, double>> _taxBreakdownFor(ChallanRow c) {
    final byRate = <double, double>{};
    for (final item in c.items) {
      if (item.taxPercentage <= 0) continue;
      byRate[item.taxPercentage] =
          (byRate[item.taxPercentage] ?? 0) + item.taxAmount;
    }
    final rates = byRate.keys.toList()..sort();
    return [
      for (final rate in rates)
        MapEntry(
          'GST${rate.toStringAsFixed(rate.truncateToDouble() == rate ? 0 : 2)} '
              '(${rate.toStringAsFixed(rate.truncateToDouble() == rate ? 0 : 2)}%)',
          byRate[rate]!,
        ),
    ];
  }

  Widget _buildOverviewMessage(String message, {VoidCallback? onRetry}) {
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

  /// The challan's saved lines (`delivery_challan_items`), shaped for the
  /// document table.
  List<ChallanItemLine> _itemLinesFor(ChallanRow c) => [
        for (final item in c.items)
          ChallanItemLine(
            name: item.productName ?? item.description ?? 'Item',
            description: item.productName == null
                ? ''
                : (item.description ?? ''),
            hsn: item.hsnCode ?? '',
            qty: item.quantity,
            rate: item.rate,
            amount: item.lineTotal,
          ),
      ];

  /// Rows ticked in the left list. Uses `read` — this runs from callbacks.
  List<ChallanRow> get _checkedRows =>
      (ref.read(deliveryChallansProvider).valueOrNull ?? const [])
          .map(ChallanRow.new)
          .where((c) => _checkedIds.contains(c.id))
          .toList();

  Future<void> _bulkUpdateStatus(String status) async {
    final api = ref.read(deliveryChallanApiServiceProvider);
    final rows = _checkedRows;
    try {
      for (final row in rows) {
        final id = row.source.id;
        if (id == null) continue;
        await api.updateStatus(id, status.toLowerCase());
      }
      ref.invalidate(deliveryChallansProvider);
      if (!mounted) return;
      setState(() => _checkedIds.clear());
      ZerpaiToast.success(context, 'Status updated for ${rows.length} challans');
    } catch (e) {
      if (!mounted) return;
      ZerpaiToast.error(context, 'Failed to update status: $e');
    }
  }

  Future<void> _bulkDelete() async {
    final api = ref.read(deliveryChallanApiServiceProvider);
    final rows = _checkedRows;
    try {
      for (final row in rows) {
        final id = row.source.id;
        if (id == null) continue;
        await api.deleteChallan(id);
      }
      ref.invalidate(deliveryChallansProvider);
      if (!mounted) return;
      setState(() => _checkedIds.clear());
      ZerpaiToast.success(context, 'Deleted ${rows.length} challans');
    } catch (e) {
      if (!mounted) return;
      ZerpaiToast.error(context, 'Failed to delete: $e');
    }
  }

  Future<void> _deleteChallan(ChallanRow row) async {
    final id = row.source.id;
    if (id == null) return;
    try {
      await ref.read(deliveryChallanApiServiceProvider).deleteChallan(id);
      ref.invalidate(deliveryChallansProvider);
      if (!mounted) return;
      ZerpaiToast.success(context, '${row.challanNumber} deleted');
      _deselectChallan();
    } catch (e) {
      if (!mounted) return;
      ZerpaiToast.error(context, 'Failed to delete: $e');
    }
  }

  void _deselectChallan() {
    _closeAttachmentPopover();
    setState(() {
      _showCommentsPanel = false;
    });
    final state = GoRouterState.of(context);
    final updatedParams = Map<String, String>.from(state.uri.queryParameters);
    updatedParams.remove('challanId');
    context.goNamed(
      state.name ?? AppRoutes.salesDeliveryChallans,
      pathParameters: state.pathParameters,
      queryParameters: updatedParams,
    );
  }

  Color _getStatusColor(String status) {
    switch (status.toUpperCase()) {
      case 'DELIVERED':
        return const Color(0xFF10B981);
      case 'RETURNED':
        return const Color(0xFFF59E0B);
      case 'OPEN':
        return const Color(0xFF3B7CFF);
      case 'DRAFT':
      default:
        return const Color(0xFF6B7280);
    }
  }

  // ─── Attachments Popover ───────────────────────────────────────────────────

  void _toggleAttachmentPopover() {
    if (_isAttachmentPopoverOpen) {
      _closeAttachmentPopover();
    } else {
      _openAttachmentPopover();
    }
  }

  void _openAttachmentPopover() {
    _attachmentOverlayEntry = _createAttachmentOverlayEntry();
    Overlay.of(context).insert(_attachmentOverlayEntry!);
    setState(() => _isAttachmentPopoverOpen = true);
  }

  void _closeAttachmentPopover() {
    _attachmentOverlayEntry?.remove();
    _attachmentOverlayEntry = null;
    if (mounted) {
      setState(() => _isAttachmentPopoverOpen = false);
    }
  }

  Future<void> _pickFiles() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['pdf', 'jpg', 'jpeg', 'png'],
      allowMultiple: true,
      withData: true,
    );

    if (!mounted || result == null || result.files.isEmpty) return;

    final currentFiles =
        _challanAttachments[_selectedChallan.challanNumber] ?? [];
    final remaining = 5 - currentFiles.length;
    if (remaining <= 0) {
      if (mounted) {
        ZerpaiToast.error(context, 'Maximum 5 files allowed');
      }
      return;
    }

    final toAdd = result.files.take(remaining).toList();
    setState(() {
      _challanAttachments[_selectedChallan.challanNumber] = [
        ...currentFiles,
        ...toAdd,
      ];
    });

    _closeAttachmentPopover();
    _openAttachmentPopover();
  }

  void _deleteFile(PlatformFile file) {
    setState(() {
      final currentFiles =
          _challanAttachments[_selectedChallan.challanNumber] ?? [];
      currentFiles.remove(file);
      _challanAttachments[_selectedChallan.challanNumber] = currentFiles;
    });

    _closeAttachmentPopover();
    _openAttachmentPopover();
  }

  OverlayEntry _createAttachmentOverlayEntry() {
    return OverlayEntry(
      builder: (context) {
        final files = _challanAttachments[_selectedChallan.challanNumber] ?? [];
        return Stack(
          children: [
            Positioned.fill(
              child: GestureDetector(
                behavior: HitTestBehavior.translucent,
                onTap: _closeAttachmentPopover,
                child: Container(color: Colors.transparent),
              ),
            ),
            CompositedTransformFollower(
              link: _attachmentLink,
              showWhenUnlinked: false,
              targetAnchor: Alignment.bottomRight,
              followerAnchor: Alignment.topRight,
              offset: const Offset(0, 8),
              child: Material(
                elevation: 12,
                borderRadius: BorderRadius.circular(6),
                color: Colors.white,
                child: Container(
                  width: 340,
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(color: AppTheme.borderColor),
                    borderRadius: BorderRadius.circular(6),
                    boxShadow: [
                      BoxShadow(
                        color: Colors.black.withValues(alpha: 0.08),
                        blurRadius: 16,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Attachments',
                            style: TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.textPrimary,
                              fontFamily: 'Inter',
                            ),
                          ),
                          InkWell(
                            onTap: _closeAttachmentPopover,
                            borderRadius: BorderRadius.circular(4),
                            child: const Padding(
                              padding: EdgeInsets.all(4),
                              child: Icon(
                                LucideIcons.x,
                                color: Colors.red,
                                size: 14,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const Divider(height: 16, color: Color(0xFFE5E7EB)),
                      if (files.isEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(vertical: 24),
                          alignment: Alignment.center,
                          child: const Text(
                            'No Files Attached',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppTheme.textSecondary,
                              fontFamily: 'Inter',
                            ),
                          ),
                        )
                      else
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 150),
                          child: SingleChildScrollView(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: files.map((file) {
                                final isImage = const [
                                  'jpg',
                                  'jpeg',
                                  'png',
                                  'gif',
                                ].contains(file.extension?.toLowerCase() ?? '');
                                return Padding(
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 6,
                                  ),
                                  child: Row(
                                    children: [
                                      Icon(
                                        isImage
                                            ? LucideIcons.image
                                            : LucideIcons.fileText,
                                        size: 14,
                                        color: AppTheme.primaryBlue,
                                      ),
                                      const SizedBox(width: 8),
                                      Expanded(
                                        child: Text(
                                          file.name,
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: AppTheme.textPrimary,
                                            fontFamily: 'Inter',
                                          ),
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      InkWell(
                                        onTap: () => _deleteFile(file),
                                        borderRadius: BorderRadius.circular(4),
                                        child: const Padding(
                                          padding: EdgeInsets.all(4),
                                          child: Icon(
                                            LucideIcons.trash2,
                                            size: 14,
                                            color: Colors.red,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                );
                              }).toList(),
                            ),
                          ),
                        ),
                      const SizedBox(height: 12),
                      CustomPaint(
                        painter: _DashedBorderPainter(
                          color: const Color(0xFFD1D5DB),
                          strokeWidth: 1.0,
                          borderRadius: 4,
                          gap: 4,
                          dashLength: 6,
                        ),
                        child: Material(
                          color: Colors.transparent,
                          child: InkWell(
                            onTap: _pickFiles,
                            borderRadius: BorderRadius.circular(4),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 16),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  const Icon(
                                    LucideIcons.upload,
                                    size: 14,
                                    color: AppTheme.primaryBlue,
                                  ),
                                  const SizedBox(width: 6),
                                  const Text(
                                    'Upload your Files',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: AppTheme.textPrimary,
                                      fontFamily: 'Inter',
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Icon(
                                    LucideIcons.checkCircle,
                                    size: 12,
                                    color: Colors.grey.shade400,
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      const Text(
                        'You can upload a maximum of 5 files, 10MB each',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 10,
                          color: AppTheme.textSecondary,
                          fontFamily: 'Inter',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }

  void _addComment() {
    final text = _commentController.text.trim();
    if (text.isEmpty) return;

    final now = DateTime.now();
    final formatter = DateFormat('dd-MM-yyyy hh:mm a');
    final dateStr = formatter.format(now);

    setState(() {
      final comments = _challanComments[_selectedChallan.challanNumber] ?? [];
      comments.insert(
        0,
        MockComment(author: 'zabnixprivatelimited', date: dateStr, text: text),
      );
      _challanComments[_selectedChallan.challanNumber] = comments;
      _commentController.clear();
    });
  }

  Widget _buildCommentComposer() {
    return Container(
      height: 122,
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: AppTheme.borderColor),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 34,
            color: const Color(0xFFF4F6F8),
            padding: const EdgeInsets.symmetric(horizontal: 14),
            child: const Row(
              children: [
                Text(
                  'B',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
                SizedBox(width: 22),
                Text(
                  'I',
                  style: TextStyle(
                    fontSize: 13,
                    fontStyle: FontStyle.italic,
                    color: AppTheme.textPrimary,
                  ),
                ),
                SizedBox(width: 22),
                Text(
                  'U',
                  style: TextStyle(
                    fontSize: 13,
                    decoration: TextDecoration.underline,
                    color: AppTheme.textPrimary,
                  ),
                ),
              ],
            ),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: TextField(
                controller: _commentController,
                style: const TextStyle(fontSize: 12),
                maxLines: null,
                decoration: const InputDecoration(
                  hintText: 'Type a comment...',
                  hintStyle: TextStyle(
                    fontSize: 12,
                    color: AppTheme.textSecondary,
                  ),
                  border: InputBorder.none,
                  isDense: true,
                  contentPadding: EdgeInsets.symmetric(vertical: 8),
                ),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 0, 0, 10),
            child: Align(
              alignment: Alignment.centerLeft,
              child: OutlinedButton(
                onPressed: _addComment,
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(0, 30),
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  foregroundColor: AppTheme.textSecondary,
                  side: const BorderSide(color: AppTheme.borderColor),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
                child: const Text(
                  'Add Comment',
                  style: TextStyle(fontSize: 11),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCommentsHistoryPanel() {
    final comments = _challanComments[_selectedChallan.challanNumber] ?? [];
    return Positioned(
      top: 0,
      right: 0,
      bottom: 0,
      child: Material(
        color: Colors.white,
        surfaceTintColor: Colors.white,
        elevation: 10,
        shadowColor: Colors.black.withValues(alpha: 0.12),
        child: Container(
          width: 360,
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(left: BorderSide(color: AppTheme.borderColor)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                height: 48,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(18, 0, 14, 0),
                  child: Row(
                    children: [
                      const Expanded(
                        child: Text(
                          'Comments & History',
                          style: TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w500,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                      ),
                      InkWell(
                        onTap: () => setState(() => _showCommentsPanel = false),
                        borderRadius: BorderRadius.circular(4),
                        child: const Padding(
                          padding: EdgeInsets.all(6),
                          child: Icon(
                            LucideIcons.x,
                            size: 16,
                            color: Colors.red,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const Divider(height: 1, color: AppTheme.borderColor),
              Expanded(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.fromLTRB(18, 16, 18, 24),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _buildCommentComposer(),
                      const SizedBox(height: 22),
                      Row(
                        children: [
                          const Text(
                            'ALL COMMENTS',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: const Color(0xFF22C55E),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              '${comments.length}',
                              style: const TextStyle(
                                fontSize: 9,
                                fontWeight: FontWeight.bold,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      const Divider(height: 1, color: AppTheme.borderColor),
                      const SizedBox(height: 22),
                      if (comments.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 24),
                          child: Center(
                            child: Text(
                              'No comments yet.',
                              style: TextStyle(
                                fontSize: 12,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ),
                        )
                      else
                        ListView.separated(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          itemCount: comments.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 20),
                          itemBuilder: (context, index) {
                            final comment = comments[index];
                            return Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Container(
                                  width: 24,
                                  height: 24,
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFFFFBEB),
                                    border: Border.all(
                                      color: const Color(0xFFFDE68A),
                                    ),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: const Icon(
                                    LucideIcons.fileText,
                                    size: 13,
                                    color: Color(0xFFF59E0B),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Row(
                                        children: [
                                          Flexible(
                                            child: Text(
                                              comment.author,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 12,
                                                fontWeight: FontWeight.w700,
                                                color: AppTheme.textPrimary,
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            '• ${comment.date}',
                                            style: const TextStyle(
                                              fontSize: 10,
                                              color: AppTheme.textSecondary,
                                            ),
                                          ),
                                        ],
                                      ),
                                      const SizedBox(height: 6),
                                      Container(
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 14,
                                          vertical: 8,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFF8FAFC),
                                          borderRadius: BorderRadius.circular(
                                            4,
                                          ),
                                        ),
                                        child: Text(
                                          comment.text,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            color: AppTheme.textPrimary,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ],
                            );
                          },
                        ),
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

  // ─── Filter Dropdown Content ───────────────────────────────────────────────

  Widget _buildFilterDropdownContent() {
    final query = _searchQuery.toLowerCase();
    final favList = _allFilters
        .where((f) => _starredValues.contains(f.label))
        .where((f) => f.label.toLowerCase().contains(query))
        .toList();
    final defaultList = _allFilters
        .where((f) => f.label.toLowerCase().contains(query))
        .toList();

    return StatefulBuilder(
      builder: (context, setMenu) {
        return Container(
          width: 270,
          color: Colors.white,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(10, 10, 10, 6),
                child: Container(
                  height: 34,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(5),
                    border: Border.all(color: AppTheme.borderColor),
                  ),
                  child: Row(
                    children: [
                      const Padding(
                        padding: EdgeInsets.symmetric(horizontal: 10),
                        child: Icon(
                          LucideIcons.search,
                          size: 14,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                      Expanded(
                        child: TextField(
                          controller: _searchController,
                          style: const TextStyle(fontSize: 12),
                          onChanged: (val) {
                            setState(() => _searchQuery = val);
                            setMenu(() {});
                          },
                          decoration: const InputDecoration(
                            hintText: 'Search Filters',
                            hintStyle: TextStyle(
                              fontSize: 12,
                              color: AppTheme.textSecondary,
                            ),
                            border: InputBorder.none,
                            isDense: true,
                            contentPadding: EdgeInsets.symmetric(vertical: 8),
                          ),
                        ),
                      ),
                      if (_searchQuery.isNotEmpty)
                        GestureDetector(
                          onTap: () {
                            _searchController.clear();
                            setState(() => _searchQuery = '');
                            setMenu(() {});
                          },
                          child: const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 6),
                            child: Icon(
                              LucideIcons.x,
                              size: 12,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 340),
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _filterSectionHeader(
                        title: 'FAVORITES',
                        count: favList.length,
                        isExpanded: _favoritesExpanded,
                        onTap: () => setState(
                          () => _favoritesExpanded = !_favoritesExpanded,
                        ),
                      ),
                      if (_favoritesExpanded)
                        ...favList.map(
                          (f) =>
                              _filterOptionRow(label: f.label, isStarred: true),
                        ),
                      _filterSectionHeader(
                        title: 'DEFAULT FILTERS',
                        count: defaultList.length,
                        isExpanded: _defaultFiltersExpanded,
                        onTap: () => setState(
                          () => _defaultFiltersExpanded =
                              !_defaultFiltersExpanded,
                        ),
                      ),
                      if (_defaultFiltersExpanded)
                        ...defaultList.map(
                          (f) => _filterOptionRow(
                            label: f.label,
                            isStarred: _starredValues.contains(f.label),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _filterSectionHeader({
    required String title,
    required int count,
    required bool isExpanded,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
        color: const Color(0xFFF9FAFB),
        child: Row(
          children: [
            Icon(
              isExpanded ? LucideIcons.chevronDown : LucideIcons.chevronRight,
              size: 13,
              color: AppTheme.textSecondary,
            ),
            const SizedBox(width: 6),
            Text(
              title,
              style: const TextStyle(
                fontSize: 10,
                fontWeight: FontWeight.bold,
                letterSpacing: 0.5,
                color: AppTheme.textSecondary,
              ),
            ),
            const Spacer(),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: AppTheme.successGreen,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$count',
                style: const TextStyle(
                  fontSize: 9,
                  fontWeight: FontWeight.bold,
                  color: Colors.white,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _filterOptionRow({required String label, required bool isStarred}) {
    final isSelected = _selectedFilter == label;

    return StatefulBuilder(
      builder: (context, setOptionState) {
        final rowBg = _hoveredFilterLabel == label
            ? AppTheme.primaryBlue
            : (isSelected
                  ? AppTheme.primaryBlue.withValues(alpha: 0.08)
                  : Colors.transparent);
        final textColor = _hoveredFilterLabel == label
            ? Colors.white
            : (isSelected ? AppTheme.primaryBlue : AppTheme.textPrimary);
        final starColor = _hoveredFilterLabel == label
            ? Colors.white
            : (isStarred ? const Color(0xFFF59E0B) : const Color(0xFFD1D5DB));

        return MouseRegion(
          onEnter: (_) => setOptionState(() => _hoveredFilterLabel = label),
          onExit: (_) => setOptionState(() => _hoveredFilterLabel = null),
          child: InkWell(
            onTap: () {
              setState(() => _selectedFilter = label);
              _filterMenuController.close();
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              color: rowBg,
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      label,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w500,
                        color: textColor,
                      ),
                    ),
                  ),
                  InkWell(
                    onTap: () {
                      setState(() {
                        if (_starredValues.contains(label)) {
                          _starredValues.remove(label);
                        } else {
                          _starredValues.add(label);
                        }
                      });
                    },
                    borderRadius: BorderRadius.circular(12),
                    child: Padding(
                      padding: const EdgeInsets.all(4),
                      child: Icon(
                        isStarred ? Icons.star : Icons.star_border,
                        size: 16,
                        color: starColor,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  String? _hoveredFilterLabel;
  bool isHoveredRow(String label) => _hoveredFilterLabel == label;

  // ─── Main Build ─────────────────────────────────────────────────────────────

  @override
  Widget build(BuildContext context) {
    final challansAsync = ref.watch(deliveryChallansProvider);

    // Every panel below reads the selected challan, so guard the states where
    // there isn't one rather than let each builder cope with null.
    if (challansAsync.isLoading) {
      return Scaffold(
        backgroundColor: Colors.white,
        body: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: const [
            SizedBox(width: 400, child: SalesOrderListSkeleton()),
            VerticalDivider(width: 1, color: AppTheme.borderColor),
            Expanded(child: SalesOrderDetailSkeleton()),
          ],
        ),
      );
    }
    if (challansAsync.hasError) {
      return Scaffold(
        backgroundColor: Colors.white,
        body: _buildOverviewMessage(
          'Unable to load delivery challans',
          onRetry: () => ref.invalidate(deliveryChallansProvider),
        ),
      );
    }
    if (_selectedChallanOrNull == null) {
      return Scaffold(
        backgroundColor: Colors.white,
        body: _buildOverviewMessage('No delivery challans yet'),
      );
    }

    final filteredChallans = _challans.where((c) {
      if (_selectedFilter != 'All') {
        if (c.status.toUpperCase() != _selectedFilter.toUpperCase()) {
          return false;
        }
      }
      if (_searchQuery.isNotEmpty) {
        final query = _searchQuery.toLowerCase();
        return c.customerName.toLowerCase().contains(query) ||
            c.challanNumber.toLowerCase().contains(query) ||
            c.amount.toString().contains(query);
      }
      return true;
    }).toList();

    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          SplitListDetailLayout(
            leftWidth: 400,
            leftHeader: _buildLeftHeader(filteredChallans),
            leftBody: _buildLeftList(filteredChallans),
            rightHeader: _buildRightHeader(),
            rightBody: _buildRightBody(),
          ),
          if (_showCommentsPanel) _buildCommentsHistoryPanel(),
        ],
      ),
    );
  }

  // ─── Left Panel Header ──────────────────────────────────────────────────────

  Widget _buildLeftHeader(List<ChallanRow> filteredList) {
    if (_checkedIds.isNotEmpty) {
      return Container(
        height: 50,
        padding: const EdgeInsets.symmetric(horizontal: AppTheme.space12),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(bottom: BorderSide(color: AppTheme.borderColor)),
        ),
        child: Row(
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: Checkbox(
                value: _checkedIds.length == filteredList.length ? true : null,
                tristate: true,
                activeColor: AppTheme.primaryBlue,
                onChanged: (_) {
                  setState(() {
                    if (_checkedIds.length == filteredList.length) {
                      _checkedIds.clear();
                    } else {
                      _checkedIds
                        ..clear()
                        ..addAll(filteredList.map((e) => e.challanNumber));
                    }
                  });
                },
              ),
            ),
            const SizedBox(width: AppTheme.space12),
            MenuAnchor(
              controller: _bulkMenuController,
              style: const MenuStyle(
                backgroundColor: WidgetStatePropertyAll(Colors.white),
                surfaceTintColor: WidgetStatePropertyAll(Colors.white),
                padding: WidgetStatePropertyAll(EdgeInsets.all(6)),
                elevation: WidgetStatePropertyAll(12),
                shadowColor: WidgetStatePropertyAll(Colors.black26),
                shape: WidgetStatePropertyAll(
                  RoundedRectangleBorder(
                    side: BorderSide(color: Color(0xFFE2E8F0)),
                    borderRadius: BorderRadius.all(Radius.circular(8)),
                  ),
                ),
              ),
              builder: (context, controller, child) {
                return OutlinedButton(
                  onPressed: () => controller.isOpen
                      ? controller.close()
                      : controller.open(),
                  style: OutlinedButton.styleFrom(
                    side: const BorderSide(color: AppTheme.borderColor),
                    backgroundColor: Colors.white,
                    foregroundColor: AppTheme.textPrimary,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    minimumSize: const Size(0, 32),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Text(
                        'Bulk Actions',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w500,
                          color: AppTheme.textPrimary,
                          fontFamily: 'Inter',
                        ),
                      ),
                      const SizedBox(width: 4),
                      Icon(
                        controller.isOpen
                            ? LucideIcons.chevronUp
                            : LucideIcons.chevronDown,
                        size: 13,
                        color: AppTheme.textSecondary,
                      ),
                    ],
                  ),
                );
              },
              menuChildren: [
                _buildMenuItem(
                  label: 'Bulk Update Status',
                  icon: LucideIcons.checkSquare,
                  onTap: () async {
                    _bulkMenuController.close();
                    final result = await showDialog<String>(
                      context: context,
                      builder: (context) => _BulkUpdateStatusDialog(
                        selectedCount: _checkedIds.length,
                      ),
                    );
                    if (result != null) {
                      await _bulkUpdateStatus(result);
                    }
                  },
                ),
                _buildMenuItem(
                  label: 'Delete',
                  icon: LucideIcons.trash2,
                  onTap: () async {
                    _bulkMenuController.close();
                    final confirmed = await showZerpaiConfirmationDialog(
                      context,
                      title: 'Delete Delivery Challans',
                      message:
                          'Are you sure you want to delete the selected delivery challans? This action cannot be undone.',
                      confirmLabel: 'Delete',
                      cancelLabel: 'Cancel',
                      variant: ZerpaiConfirmationVariant.danger,
                    );
                    if (confirmed) {
                      await _bulkDelete();
                    }
                  },
                ),
              ],
            ),
            const SizedBox(width: AppTheme.space12),
            Container(width: 1, height: 20, color: AppTheme.borderColor),
            const SizedBox(width: AppTheme.space12),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: const Color(0xFFEFF6FF),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '${_checkedIds.length}',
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
              onTap: () => setState(() => _checkedIds.clear()),
              child: Icon(Icons.close, color: AppTheme.errorRed, size: 16),
            ),
          ],
        ),
      );
    }

    return Container(
      height: 50,
      padding: const EdgeInsets.symmetric(horizontal: AppTheme.space12),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: AppTheme.borderColor)),
      ),
      child: Row(
        children: [
          MenuAnchor(
            controller: _filterMenuController,
            style: const MenuStyle(
              backgroundColor: WidgetStatePropertyAll(Colors.white),
              surfaceTintColor: WidgetStatePropertyAll(Colors.white),
              padding: WidgetStatePropertyAll(EdgeInsets.zero),
              elevation: WidgetStatePropertyAll(8),
            ),
            builder: (context, controller, child) {
              final isOpen = controller.isOpen;
              return InkWell(
                onTap: () => isOpen ? controller.close() : controller.open(),
                borderRadius: BorderRadius.circular(4),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 2,
                    vertical: 4,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _selectedFilter == 'All'
                            ? 'All Delivery Cha...'
                            : _selectedFilter,
                        style: const TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.textPrimary,
                        ),
                      ),
                      const SizedBox(width: AppTheme.space4),
                      Icon(
                        isOpen
                            ? LucideIcons.chevronUp
                            : LucideIcons.chevronDown,
                        size: 14,
                        color: AppTheme.primaryBlue,
                      ),
                    ],
                  ),
                ),
              );
            },
            menuChildren: [_buildFilterDropdownContent()],
          ),
          const Spacer(),
          Container(
            width: 24,
            height: 24,
            decoration: BoxDecoration(
              color: AppTheme.successGreen,
              borderRadius: BorderRadius.circular(4),
            ),
            child: IconButton(
              padding: EdgeInsets.zero,
              icon: const Icon(LucideIcons.plus, size: 14, color: Colors.white),
              onPressed: () {
                final orgId = resolveOrgSystemId(context);
                context.go('/$orgId${AppRoutes.salesDeliveryChallansCreate}');
              },
            ),
          ),
          const SizedBox(width: 8),
          MenuAnchor(
            controller: _leftMoreMenuController,
            style: const MenuStyle(
              backgroundColor: WidgetStatePropertyAll(Colors.white),
              surfaceTintColor: WidgetStatePropertyAll(Colors.white),
              padding: WidgetStatePropertyAll(EdgeInsets.all(6)),
              elevation: WidgetStatePropertyAll(12),
              shadowColor: WidgetStatePropertyAll(Colors.black26),
              shape: WidgetStatePropertyAll(
                RoundedRectangleBorder(
                  side: BorderSide(color: Color(0xFFE2E8F0)),
                  borderRadius: BorderRadius.all(Radius.circular(8)),
                ),
              ),
            ),
            builder: (context, controller, child) {
              return Container(
                width: 24,
                height: 24,
                decoration: BoxDecoration(
                  color: controller.isOpen
                      ? const Color(0xFFE5E7EB)
                      : Colors.white,
                  borderRadius: BorderRadius.circular(4),
                  border: Border.all(color: AppTheme.borderColor),
                ),
                child: IconButton(
                  padding: EdgeInsets.zero,
                  icon: Icon(
                    LucideIcons.moreHorizontal,
                    size: 14,
                    color: controller.isOpen
                        ? AppTheme.primaryBlue
                        : AppTheme.textSecondary,
                  ),
                  onPressed: () => controller.isOpen
                      ? controller.close()
                      : controller.open(),
                ),
              );
            },
            menuChildren: [
              // ── Sort by (with submenu) ──
              _buildSubMenuAnchorItem(),
              const Divider(height: 1, color: AppTheme.borderColor),
              _buildMenuItem(
                label: 'Export Delivery Challans',
                icon: LucideIcons.download,
                onTap: () {
                  _leftMoreMenuController.close();
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Exporting delivery challans...'),
                    ),
                  );
                },
              ),
              const Divider(height: 1, color: AppTheme.borderColor),
              _buildMenuItem(
                label: 'Preferences',
                icon: LucideIcons.settings,
                onTap: () => _leftMoreMenuController.close(),
              ),
              _buildMenuItem(
                label: 'Manage Custom Fields',
                icon: LucideIcons.layoutList,
                onTap: () => _leftMoreMenuController.close(),
              ),
              const Divider(height: 1, color: AppTheme.borderColor),
              _buildMenuItem(
                label: 'Refresh List',
                icon: LucideIcons.refreshCw,
                onTap: () {
                  _leftMoreMenuController.close();
                  setState(() {});
                },
              ),
              _buildMenuItem(
                label: 'Reset Column Width',
                icon: LucideIcons.columns,
                onTap: () => _leftMoreMenuController.close(),
              ),
            ],
          ),
        ],
      ),
    );
  }

  // ─── Left Panel List ────────────────────────────────────────────────────────

  Widget _buildLeftList(List<ChallanRow> filteredList) {
    return Container(
      color: Colors.white,
      child: ListView.separated(
        itemCount: filteredList.length,
        separatorBuilder: (context, index) =>
            const Divider(height: 1, color: AppTheme.borderColor),
        itemBuilder: (context, index) {
          final challan = filteredList[index];
          final isDetailSelected =
              challan.challanNumber == _selectedChallan.challanNumber;
          final isChecked = _checkedIds.contains(challan.challanNumber);

          Color rowBg = Colors.transparent;
          if (isChecked) {
            rowBg = AppTheme.primaryBlue.withValues(alpha: 0.06);
          } else if (isDetailSelected) {
            rowBg = AppTheme.selectionActiveBg;
          } else if (_hoveredId == challan.challanNumber) {
            rowBg = AppTheme.bgHover;
          }

          return MouseRegion(
            onEnter: (_) => setState(() => _hoveredId = challan.challanNumber),
            onExit: (_) => setState(() {
              if (_hoveredId == challan.challanNumber) _hoveredId = null;
            }),
            child: GestureDetector(
              onTap: () => _selectChallan(challan),
              child: Container(
                color: rowBg,
                padding: const EdgeInsets.symmetric(
                  horizontal: AppTheme.space8,
                  vertical: AppTheme.space12,
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: 28,
                      child: SizedBox(
                        width: 18,
                        height: 18,
                        child: Checkbox(
                          value: isChecked,
                          activeColor: AppTheme.primaryBlue,
                          side: const BorderSide(
                            color: Color(0xFFB0B8C1),
                            width: 1.5,
                          ),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(3),
                          ),
                          onChanged: (checked) {
                            setState(() {
                              if (checked == true) {
                                _checkedIds.add(challan.challanNumber);
                              } else {
                                _checkedIds.remove(challan.challanNumber);
                              }
                            });
                          },
                        ),
                      ),
                    ),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Text(
                                  challan.customerName,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w500,
                                    color: AppTheme.textPrimary,
                                  ),
                                ),
                              ),
                              Text(
                                _currencyFormat.format(challan.amount),
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.textPrimary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppTheme.space4),
                          Row(
                            children: [
                              Text(
                                challan.challanNumber,
                                style: const TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w600,
                                  color: AppTheme.primaryBlue,
                                ),
                              ),
                              const SizedBox(width: AppTheme.space4),
                              const Text(
                                '•',
                                style: TextStyle(
                                  fontSize: 11,
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                              const SizedBox(width: AppTheme.space4),
                              Text(
                                challan.date,
                                style: const TextStyle(
                                  fontSize: 11,
                                  color: AppTheme.textSecondary,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: AppTheme.space4),
                          Text(
                            challan.status.toUpperCase(),
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight: FontWeight.bold,
                              color: _getStatusColor(challan.status),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  // ─── Right Detail Header ────────────────────────────────────────────────────

  /// The single forward action for the current status, or null when the
  /// challan has reached a state with no next step (delivered, returned, …).
  /// Drives the status button in the action bar: Draft → Open → Delivered.
  ({String label, IconData icon, String nextStatus})? _statusTransition(
    ChallanRow c,
  ) {
    switch (c.source.status) {
      case 'draft':
        return (
          label: 'Convert to Open',
          icon: LucideIcons.checkCircle,
          nextStatus: 'approved',
        );
      case 'approved':
        return (
          label: 'Mark as Delivered',
          icon: LucideIcons.checkSquare,
          nextStatus: 'delivered',
        );
      default:
        return null;
    }
  }

  Widget? _buildRightHeader() {
    final transition = _statusTransition(_selectedChallan);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          height: 50,
          padding: const EdgeInsets.symmetric(horizontal: AppTheme.space16),
          color: Colors.white,
          child: Row(
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Text(
                    'Location: ${_selectedChallan.location}',
                    style: const TextStyle(
                      fontSize: 11.5,
                      color: AppTheme.textSecondary,
                      fontFamily: 'Inter',
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    _selectedChallan.challanNumber,
                    style: const TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.textPrimary,
                      fontFamily: 'Inter',
                    ),
                  ),
                ],
              ),
              const Spacer(),
              CompositedTransformTarget(
                link: _attachmentLink,
                child: _buildIconButton(
                  LucideIcons.paperclip,
                  onTap: _toggleAttachmentPopover,
                  isActive: _isAttachmentPopoverOpen,
                ),
              ),
              const SizedBox(width: AppTheme.space8),
              _buildIconButton(
                LucideIcons.messageSquare,
                onTap: () {
                  setState(() {
                    _showCommentsPanel = !_showCommentsPanel;
                  });
                },
                isActive: _showCommentsPanel,
              ),
              const SizedBox(width: AppTheme.space8),
              InkWell(
                onTap: _deselectChallan,
                borderRadius: BorderRadius.circular(4),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: Icon(
                    LucideIcons.x,
                    color: Colors.red.shade600,
                    size: 16,
                  ),
                ),
              ),
            ],
          ),
        ),
        Container(
          height: 42,
          padding: const EdgeInsets.symmetric(horizontal: AppTheme.space16),
          decoration: const BoxDecoration(
            color: Color(0xFFF5F7FB),
            border: Border(
              bottom: BorderSide(color: AppTheme.borderColor),
              top: BorderSide(color: AppTheme.borderColor),
            ),
          ),
          child: Row(
            children: [
              // Edit is only offered while the challan is still editable
              // (draft or open); once delivered onward it is locked, so the
              // tab is hidden — the same condition that shows a status action.
              if (transition != null) ...[
                _buildFlatActionTab(
                  LucideIcons.pencil,
                  'Edit',
                  onTap: () {
                    final orgId = resolveOrgSystemId(context);
                    context.go(
                      '/$orgId${AppRoutes.salesDeliveryChallansCreate}',
                    );
                  },
                ),
                _buildTabSeparator(),
              ],
              MenuAnchor(
                controller: _pdfPrintMenuController,
                style: const MenuStyle(
                  backgroundColor: WidgetStatePropertyAll(Colors.white),
                  surfaceTintColor: WidgetStatePropertyAll(Colors.white),
                  padding: WidgetStatePropertyAll(EdgeInsets.all(6)),
                  elevation: WidgetStatePropertyAll(12),
                  shadowColor: WidgetStatePropertyAll(Colors.black26),
                  shape: WidgetStatePropertyAll(
                    RoundedRectangleBorder(
                      side: BorderSide(color: Color(0xFFE2E8F0)),
                      borderRadius: BorderRadius.all(Radius.circular(8)),
                    ),
                  ),
                ),
                builder: (context, controller, child) {
                  return _HoverTabButton(
                    active: controller.isOpen,
                    onTap: () => controller.isOpen
                        ? controller.close()
                        : controller.open(),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          LucideIcons.fileText,
                          size: 14,
                          color: AppTheme.textSecondary,
                        ),
                        const SizedBox(width: AppTheme.space6),
                        const Text(
                          'PDF/Print',
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w400,
                            color: AppTheme.textPrimary,
                          ),
                        ),
                        const SizedBox(width: AppTheme.space2),
                        Icon(
                          controller.isOpen
                              ? LucideIcons.chevronUp
                              : LucideIcons.chevronDown,
                          size: 10,
                          color: AppTheme.textSecondary,
                        ),
                      ],
                    ),
                  );
                },
                menuChildren: [
                  _buildMenuItem(
                    label: 'PDF',
                    icon: LucideIcons.fileText,
                    onTap: () => _pdfPrintMenuController.close(),
                  ),
                  _buildMenuItem(
                    label: 'Print',
                    icon: LucideIcons.printer,
                    onTap: () => _pdfPrintMenuController.close(),
                  ),
                ],
              ),
              if (transition != null) ...[
                _buildTabSeparator(),
                _buildFlatActionTab(
                  transition.icon,
                  transition.label,
                  onTap: () =>
                      _updateStatus(_selectedChallan, transition.nextStatus),
                ),
              ],
              _buildTabSeparator(),
              MenuAnchor(
                controller: _rightMoreMenuController,
                style: const MenuStyle(
                  backgroundColor: WidgetStatePropertyAll(Colors.white),
                  surfaceTintColor: WidgetStatePropertyAll(Colors.white),
                  padding: WidgetStatePropertyAll(EdgeInsets.all(6)),
                  elevation: WidgetStatePropertyAll(12),
                  shadowColor: WidgetStatePropertyAll(Colors.black26),
                  shape: WidgetStatePropertyAll(
                    RoundedRectangleBorder(
                      side: BorderSide(color: Color(0xFFE2E8F0)),
                      borderRadius: BorderRadius.all(Radius.circular(8)),
                    ),
                  ),
                ),
                builder: (context, controller, child) {
                  return MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: GestureDetector(
                      onTap: () => controller.isOpen
                          ? controller.close()
                          : controller.open(),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: controller.isOpen
                              ? const Color(0xFFE9EDF0)
                              : Colors.transparent,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Icon(
                          LucideIcons.moreHorizontal,
                          size: 16,
                          color: controller.isOpen
                              ? AppTheme.primaryBlue
                              : AppTheme.textSecondary,
                        ),
                      ),
                    ),
                  );
                },
                menuChildren: [
                  _buildMenuItem(
                    label: 'Convert to Invoice',
                    onTap: () {
                      _rightMoreMenuController.close();
                      final id = _selectedChallan.source.id;
                      if (id == null) return;
                      // Open the invoice create page prefilled from this
                      // challan's customer and line items.
                      final orgId = resolveOrgSystemId(context);
                      context.go(
                        '/$orgId${AppRoutes.salesInvoicesCreate}'
                        '?fromChallanId=$id',
                      );
                    },
                  ),
                  // A delivered challan can be reverted to Open; an open one
                  // can be marked Returned. Other states offer neither.
                  if (_selectedChallan.source.status == 'delivered')
                    _buildMenuItem(
                      label: 'Revert to Open',
                      onTap: () async {
                        _rightMoreMenuController.close();
                        final row = _selectedChallan;
                        final confirmed = await showZerpaiConfirmationDialog(
                          context,
                          title:
                              'Are you sure you want to change the status '
                              'back to Open?',
                          message: '',
                          confirmLabel: 'Yes',
                          cancelLabel: 'Cancel',
                          variant: ZerpaiConfirmationVariant.warning,
                        );
                        if (confirmed) {
                          await _updateStatus(row, 'approved');
                        }
                      },
                    )
                  else if (_selectedChallan.source.status == 'approved')
                    _buildMenuItem(
                      label: 'Mark as Returned',
                      onTap: () async {
                        _rightMoreMenuController.close();
                        final row = _selectedChallan;
                        final confirmed = await showZerpaiConfirmationDialog(
                          context,
                          title:
                              'Once the status has been marked as returned, '
                              'you cannot revert it or make any other changes. '
                              'Are you sure you want to change the status to '
                              'returned?',
                          message: '',
                          confirmLabel: 'Return',
                          cancelLabel: 'Cancel',
                          variant: ZerpaiConfirmationVariant.warning,
                        );
                        if (confirmed) {
                          await _updateStatus(row, 'returned');
                        }
                      },
                    ),
                  _buildMenuItem(
                    label: 'Add e-Way Bill Details',
                    onTap: () {
                      _rightMoreMenuController.close();
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            'e-Way Bill details added for ${_selectedChallan.challanNumber}',
                          ),
                        ),
                      );
                    },
                  ),
                  _buildMenuItem(
                    label: 'Clone',
                    onTap: () {
                      _rightMoreMenuController.close();
                      _cloneChallan(_selectedChallan);
                    },
                  ),
                  _buildMenuItem(
                    label: 'Delete',
                    onTap: () async {
                      _rightMoreMenuController.close();
                      final confirmed = await showZerpaiConfirmationDialog(
                        context,
                        title: 'Delete Delivery Challan',
                        message:
                            'Are you sure you want to delete this delivery challan? This action cannot be undone.',
                        confirmLabel: 'Delete',
                        cancelLabel: 'Cancel',
                        variant: ZerpaiConfirmationVariant.danger,
                      );
                      if (confirmed) {
                        await _deleteChallan(_selectedChallan);
                      }
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildIconButton(
    IconData icon, {
    required VoidCallback onTap,
    bool isActive = false,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: Container(
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: isActive ? const Color(0xFFEFF6FF) : Colors.transparent,
          borderRadius: BorderRadius.circular(4),
          border: Border.all(
            color: isActive ? AppTheme.primaryBlue : AppTheme.borderColor,
          ),
        ),
        child: Icon(
          icon,
          size: 14,
          color: isActive ? AppTheme.primaryBlue : AppTheme.textSecondary,
        ),
      ),
    );
  }

  Widget _buildFlatActionTab(
    IconData icon,
    String label, {
    required VoidCallback onTap,
  }) {
    return _HoverTabButton(
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: AppTheme.textSecondary),
          const SizedBox(width: AppTheme.space6),
          Text(
            label,
            style: const TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w400,
              color: AppTheme.textPrimary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTabSeparator() {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppTheme.space12),
      child: Container(width: 1, height: 14, color: AppTheme.borderColor),
    );
  }

  Widget _buildMenuItem({
    required String label,
    IconData? icon,
    required VoidCallback onTap,
    double width = 200,
  }) {
    bool isHovered = false;
    return StatefulBuilder(
      builder: (context, setMenuItemState) {
        return MouseRegion(
          cursor: SystemMouseCursors.click,
          onEnter: (_) => setMenuItemState(() => isHovered = true),
          onExit: (_) => setMenuItemState(() => isHovered = false),
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 2),
            child: InkWell(
              onTap: onTap,
              borderRadius: BorderRadius.circular(6),
              child: Container(
                width: width,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: isHovered ? AppTheme.primaryBlue : Colors.transparent,
                  borderRadius: BorderRadius.circular(6),
                ),
                alignment: Alignment.centerLeft,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (icon != null) ...[
                      Icon(
                        icon,
                        size: 14,
                        color: isHovered
                            ? Colors.white
                            : AppTheme.textSecondary,
                      ),
                      const SizedBox(width: 8),
                    ],
                    Flexible(
                      child: Text(
                        label,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Inter',
                          fontSize: 13,
                          fontWeight: FontWeight.w400,
                          color: isHovered
                              ? Colors.white
                              : AppTheme.textPrimary,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  // ─── Sort by submenu item ────────────────────────────────────────────────────

  Widget _buildSubMenuAnchorItem() {
    const sortFields = ['Date', 'Customer Name', 'Challan Number', 'Amount'];
    return MenuAnchor(
      controller: _sortByMenuController,
      alignmentOffset: const Offset(8, -8),
      style: const MenuStyle(
        backgroundColor: WidgetStatePropertyAll(Colors.white),
        surfaceTintColor: WidgetStatePropertyAll(Colors.white),
        padding: WidgetStatePropertyAll(EdgeInsets.all(6)),
        elevation: WidgetStatePropertyAll(12),
        shadowColor: WidgetStatePropertyAll(Colors.black26),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(
            side: BorderSide(color: Color(0xFFE2E8F0)),
            borderRadius: BorderRadius.all(Radius.circular(8)),
          ),
        ),
      ),
      menuChildren: sortFields.map((field) {
        bool isFieldHovered = false;
        return StatefulBuilder(
          builder: (context, setFieldState) {
            final isSelected = _sortField == field;
            return MouseRegion(
              cursor: SystemMouseCursors.click,
              onEnter: (_) => setFieldState(() => isFieldHovered = true),
              onExit: (_) => setFieldState(() => isFieldHovered = false),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: InkWell(
                  onTap: () {
                    setState(() {
                      if (_sortField == field) {
                        _sortAscending = !_sortAscending;
                      } else {
                        _sortField = field;
                        _sortAscending = true;
                      }
                    });
                    _sortByMenuController.close();
                    _leftMoreMenuController.close();
                  },
                  borderRadius: BorderRadius.circular(6),
                  child: Container(
                    width: 160,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: isFieldHovered
                          ? AppTheme.primaryBlue
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      children: [
                        SizedBox(
                          width: 16,
                          child: isSelected
                              ? Icon(
                                  _sortAscending
                                      ? LucideIcons.arrowUp
                                      : LucideIcons.arrowDown,
                                  size: 12,
                                  color: isFieldHovered
                                      ? Colors.white
                                      : AppTheme.primaryBlue,
                                )
                              : const SizedBox.shrink(),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            field,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 13,
                              fontWeight: FontWeight.w400,
                              color: isFieldHovered
                                  ? Colors.white
                                  : AppTheme.textPrimary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      }).toList(),
      builder: (context, controller, child) {
        bool isHovered = false;
        return StatefulBuilder(
          builder: (context, setSortState) {
            return MouseRegion(
              cursor: SystemMouseCursors.click,
              onEnter: (_) {
                setSortState(() => isHovered = true);
                if (!controller.isOpen) controller.open();
              },
              onExit: (_) {
                setSortState(() => isHovered = false);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: InkWell(
                  onTap: () => controller.isOpen
                      ? controller.close()
                      : controller.open(),
                  borderRadius: BorderRadius.circular(6),
                  child: Container(
                    width: 200,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: isHovered
                          ? AppTheme.primaryBlue
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          LucideIcons.arrowUpDown,
                          size: 14,
                          color: isHovered
                              ? Colors.white
                              : AppTheme.textSecondary,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            'Sort by',
                            style: TextStyle(
                              fontFamily: 'Inter',
                              fontSize: 13,
                              fontWeight: FontWeight.w400,
                              color: isHovered
                                  ? Colors.white
                                  : AppTheme.textPrimary,
                            ),
                          ),
                        ),
                        Icon(
                          LucideIcons.chevronRight,
                          size: 12,
                          color: isHovered
                              ? Colors.white
                              : AppTheme.textSecondary,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }

  // ─── Right Detail Body ──────────────────────────────────────────────────────

  Widget _buildRightBody() {
    final c = _selectedChallan;
    return Consumer(
      builder: (context, ref, child) {
        final orgSettings = ref.watch(orgSettingsProvider).asData?.value;
        return Container(
          color: Colors.white,
          width: double.infinity,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(16, 64, 16, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Aligned to the PDF card's left edge (same centered maxWidth),
                // so it sits at the document's top-left.
                Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 900),
                    child: Container(
                      alignment: Alignment.centerLeft,
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Text(
                        'Invoice Status: ${c.invoiceStatus}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: Colors.black,
                          fontFamily: 'Inter',
                        ),
                      ),
                    ),
                  ),
                ),
                Center(
                  child: MouseRegion(
                    onEnter: (_) => setState(() => _isHoveringInvoice = true),
                    onExit: (_) => setState(() => _isHoveringInvoice = false),
                    child: Container(
                      // Fill the detail pane instead of a fixed 720, capped so
                      // the document stays readable on very wide screens.
                      width: double.infinity,
                      constraints: const BoxConstraints(maxWidth: 900),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        border: Border.all(color: const Color(0xFFE5E7EB)),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.05),
                            blurRadius: 10,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: ClipRect(
                        child: Stack(
                          children: [
                            Positioned(
                              top: 0,
                              left: 0,
                              child: _PdfCornerRibbon(
                                label: c.status,
                                color: _getStatusColor(c.status),
                              ),
                            ),
                            Positioned(
                              top: 0,
                              right: 0,
                              child: AnimatedOpacity(
                                opacity:
                                    (_isHoveringInvoice ||
                                        _customizeMenuController.isOpen)
                                    ? 1.0
                                    : 0.0,
                                duration: const Duration(milliseconds: 150),
                                child: IgnorePointer(
                                  ignoring:
                                      !(_isHoveringInvoice ||
                                          _customizeMenuController.isOpen),
                                  child: MenuAnchor(
                                    controller: _customizeMenuController,
                                    onClose: () => setState(() {}),
                                    alignmentOffset: Offset.zero,
                                    style: const MenuStyle(
                                      minimumSize: WidgetStatePropertyAll(
                                        Size(180, 0),
                                      ),
                                      backgroundColor: WidgetStatePropertyAll(
                                        Colors.white,
                                      ),
                                      surfaceTintColor: WidgetStatePropertyAll(
                                        Colors.white,
                                      ),
                                      padding: WidgetStatePropertyAll(
                                        EdgeInsets.all(6),
                                      ),
                                      elevation: WidgetStatePropertyAll(12),
                                      shadowColor: WidgetStatePropertyAll(
                                        Colors.black26,
                                      ),
                                      shape: WidgetStatePropertyAll(
                                        RoundedRectangleBorder(
                                          side: BorderSide(
                                            color: Color(0xFFE2E8F0),
                                          ),
                                          borderRadius: BorderRadius.all(
                                            Radius.circular(8),
                                          ),
                                        ),
                                      ),
                                    ),
                                    builder: (context, controller, child) {
                                      return MouseRegion(
                                        cursor: SystemMouseCursors.click,
                                        child: GestureDetector(
                                          onTap: () {
                                            if (controller.isOpen) {
                                              controller.close();
                                            } else {
                                              controller.open();
                                            }
                                            setState(() {});
                                          },
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 10,
                                              vertical: 8,
                                            ),
                                            decoration: const BoxDecoration(
                                              color: Color(0xFF22B378),
                                              borderRadius: BorderRadius.only(
                                                topRight: Radius.circular(4),
                                                bottomLeft: Radius.circular(4),
                                              ),
                                            ),
                                            child: Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                const Icon(
                                                  LucideIcons.settings,
                                                  size: 14,
                                                  color: Colors.white,
                                                ),
                                                const SizedBox(width: 6),
                                                const Text(
                                                  'Customize',
                                                  style: TextStyle(
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w500,
                                                    color: Colors.white,
                                                    fontFamily: 'Inter',
                                                  ),
                                                ),
                                                const SizedBox(width: 4),
                                                Icon(
                                                  controller.isOpen
                                                      ? LucideIcons.chevronUp
                                                      : LucideIcons.chevronDown,
                                                  size: 12,
                                                  color: Colors.white,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      );
                                    },
                                    menuChildren: [
                                      _buildMenuItem(
                                        label: 'Standard Template',
                                        width: 180,
                                        onTap: () =>
                                            _customizeMenuController.close(),
                                      ),
                                      _buildMenuItem(
                                        label: 'Change Template',
                                        width: 180,
                                        onTap: () =>
                                            _customizeMenuController.close(),
                                      ),
                                      _buildMenuItem(
                                        label: 'Edit Template',
                                        width: 180,
                                        onTap: () =>
                                            _customizeMenuController.close(),
                                      ),
                                      _buildMenuItem(
                                        label: 'Update Logo & Address',
                                        width: 180,
                                        onTap: () =>
                                            _customizeMenuController.close(),
                                      ),
                                      _buildMenuItem(
                                        label: 'Manage Custom Fields',
                                        width: 180,
                                        onTap: () =>
                                            _customizeMenuController.close(),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ),
                            Padding(
                              // Top clears the corner status ribbon so the logo
                              // and content sit below it.
                              padding: const EdgeInsets.fromLTRB(
                                40,
                                96,
                                40,
                                48,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisAlignment:
                                        MainAxisAlignment.spaceBetween,
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            _buildCompanyLogo(orgSettings),
                                            const SizedBox(height: 16),
                                            Text(
                                              orgSettings?.name
                                                      .trim()
                                                      .toUpperCase() ??
                                                  '',
                                              style: const TextStyle(
                                                fontFamily: 'Inter',
                                                fontWeight: FontWeight.bold,
                                                fontSize: 12,
                                                color: Colors.black,
                                              ),
                                            ),
                                            const SizedBox(height: 4),
                                            _buildCompanyAddressText(
                                              orgSettings,
                                            ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 24),
                                      Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.end,
                                        children: [
                                          const Text(
                                            'DELIVERY',
                                            style: TextStyle(
                                              fontFamily: 'Inter',
                                              fontSize: 28,
                                              fontWeight: FontWeight.w300,
                                              letterSpacing: 2,
                                              color: Colors.black,
                                            ),
                                          ),
                                          const Text(
                                            'CHALLAN',
                                            style: TextStyle(
                                              fontFamily: 'Inter',
                                              fontSize: 28,
                                              fontWeight: FontWeight.w300,
                                              letterSpacing: 2,
                                              color: Colors.black,
                                            ),
                                          ),
                                          const SizedBox(height: 8),
                                          Text(
                                            'Delivery Challan# ${c.challanNumber}',
                                            style: const TextStyle(
                                              fontFamily: 'Inter',
                                              fontSize: 12,
                                              fontWeight: FontWeight.bold,
                                              color: Colors.black,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 32),
                                  Row(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Expanded(
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            const Text(
                                              'Deliver To',
                                              style: TextStyle(
                                                fontFamily: 'Inter',
                                                fontSize: 11,
                                                color: Colors.black,
                                              ),
                                            ),
                                            const SizedBox(height: 4),
                                            Text(
                                              c.customerName,
                                              style: const TextStyle(
                                                fontFamily: 'Inter',
                                                fontSize: 12,
                                                fontWeight: FontWeight.bold,
                                                color: AppTheme.primaryBlue,
                                              ),
                                            ),
                                            const SizedBox(height: 16),
                                            if (c.placeOfSupply.isNotEmpty)
                                              Text(
                                                'Place Of Supply: '
                                                '${c.placeOfSupply}',
                                                style: const TextStyle(
                                                  fontFamily: 'Inter',
                                                  fontSize: 11,
                                                  color: Colors.black,
                                                ),
                                              ),
                                          ],
                                        ),
                                      ),
                                      const SizedBox(width: 24),
                                      Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.end,
                                        children: [
                                          Row(
                                            children: [
                                              const Text(
                                                'Challan Date : ',
                                                style: TextStyle(
                                                  fontFamily: 'Inter',
                                                  fontSize: 11,
                                                  color: Colors.black,
                                                ),
                                              ),
                                              Text(
                                                c.date,
                                                style: const TextStyle(
                                                  fontFamily: 'Inter',
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w500,
                                                  color: Colors.black,
                                                ),
                                              ),
                                            ],
                                          ),
                                          const SizedBox(height: 12),
                                          Row(
                                            children: [
                                              const Text(
                                                'Challan Type : ',
                                                style: TextStyle(
                                                  fontFamily: 'Inter',
                                                  fontSize: 11,
                                                  color: Colors.black,
                                                ),
                                              ),
                                              Text(
                                                c.challanType ==
                                                        'Supply on Approval'
                                                    ? 'Supply of Liquid Gas'
                                                    : c.challanType,
                                                style: const TextStyle(
                                                  fontFamily: 'Inter',
                                                  fontSize: 11,
                                                  fontWeight: FontWeight.w500,
                                                  color: Colors.black,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ],
                                      ),
                                    ],
                                  ),
                                  const SizedBox(height: 32),
                                  _buildDocumentItemsTable(c),
                                  const SizedBox(height: 32),
                                  _buildDocumentTotalsSection(c),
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

  Widget _buildCompanyLogo(OrgSettings? orgSettings) {
    final logoUrl = orgSettings?.logoUrl;
    if (logoUrl != null && logoUrl.trim().isNotEmpty) {
      return Container(
        width: 180,
        height: 70,
        padding: const EdgeInsets.all(6),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: const Color(0xFFE5E7EB)),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Image.network(
          logoUrl,
          fit: BoxFit.contain,
          errorBuilder: (_, __, ___) => _buildFallbackLogo(orgSettings),
        ),
      );
    }
    return _buildFallbackLogo(orgSettings);
  }

  /// Shown when the org has no logo (or it fails to load): the org's own name
  /// on the placeholder tile.
  Widget _buildFallbackLogo(OrgSettings? orgSettings) {
    final name = (orgSettings?.name ?? '').trim();
    return Container(
      width: 180,
      height: 70,
      decoration: BoxDecoration(
        color: const Color(0xFF0D0D0D),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(color: const Color(0xFF1F2937)),
      ),
      child: Stack(
        children: [
          Positioned.fill(child: CustomPaint(painter: _MatrixRainPainter())),
          Center(
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 6,
                  height: 6,
                  decoration: const BoxDecoration(
                    color: Color(0xFFEF4444),
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    name.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Colors.white,
                      fontFamily: 'Inter',
                      fontSize: 14,
                      fontWeight: FontWeight.w900,
                      letterSpacing: 2,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Letterhead address for the org that owns the document. Reads the
  /// organisation's own address fields, not the payment stub address (that one
  /// is a separate address, stored as JSON).
  Widget _buildCompanyAddressText(OrgSettings? orgSettings) {
    if (orgSettings == null) return const SizedBox.shrink();

    final lines = orgSettings.letterheadAddressLines;
    final gstin = (orgSettings.gstin ?? orgSettings.companyIdValue ?? '').trim();
    final gstinLabel = orgSettings.companyIdLabel?.trim().isNotEmpty == true
        ? orgSettings.companyIdLabel!.trim()
        : 'GSTIN';
    final phone = (orgSettings.phone ?? '').trim();
    final email = (orgSettings.email ?? '').trim();

    const style = TextStyle(
      fontFamily: 'Inter',
      fontSize: 10,
      color: Colors.black,
      height: 1.4,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (lines.isNotEmpty) Text(lines.join('\n'), style: style),
        if (gstin.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text('$gstinLabel $gstin', style: style),
        ],
        if (phone.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(phone, style: style),
        ],
        if (email.isNotEmpty) ...[
          const SizedBox(height: 2),
          Text(email, style: style),
        ],
      ],
    );
  }

  Widget _buildDocumentItemsTable(ChallanRow c) {
    final itemsList = _itemLinesFor(c);

    return Column(
      children: [
        Container(
          color: const Color(0xFF2C2C2C),
            padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
            child: const Row(
              children: [
                SizedBox(
                  width: 30,
                  child: Text(
                    '#',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'Inter',
                    ),
                  ),
                ),
                Expanded(
                  flex: 8,
                  child: Text(
                    'Item & Description',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'Inter',
                    ),
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: Text(
                    'HSN/SAC',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'Inter',
                    ),
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: Text(
                    'Qty',
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'Inter',
                    ),
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: Text(
                    'Rate',
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'Inter',
                    ),
                  ),
                ),
                Expanded(
                  flex: 3,
                  child: Text(
                    'Amount',
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: 10,
                      fontWeight: FontWeight.bold,
                      fontFamily: 'Inter',
                    ),
                  ),
                ),
              ],
            ),
          ),
          ...List.generate(itemsList.length, (index) {
            final item = itemsList[index];
            return Container(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
              decoration: const BoxDecoration(
                // A line under every item; no surrounding box.
                border: Border(
                  bottom: BorderSide(color: Color(0xFFE5E7EB)),
                ),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 30,
                    child: Text(
                      '${index + 1}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontFamily: 'Inter',
                        color: Colors.black,
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 8,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          item.name,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            fontFamily: 'Inter',
                            color: Colors.black,
                          ),
                        ),
                        if (item.description.isNotEmpty) ...[
                          const SizedBox(height: 2),
                          Text(
                            item.description,
                            style: const TextStyle(
                              fontSize: 10,
                              fontFamily: 'Inter',
                              color: Colors.black,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  Expanded(
                    flex: 3,
                    child: Text(
                      item.hsn,
                      style: const TextStyle(
                        fontSize: 11,
                        fontFamily: 'Inter',
                        color: Colors.black,
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 3,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          item.qty.toStringAsFixed(2),
                          style: const TextStyle(
                            fontSize: 11,
                            fontFamily: 'Inter',
                            color: Colors.black,
                          ),
                        ),
                        Text(
                          item.unit,
                          style: const TextStyle(
                            fontSize: 9,
                            fontFamily: 'Inter',
                            color: Colors.black,
                            fontWeight: FontWeight.normal,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Expanded(
                    flex: 3,
                    child: Text(
                      _currencyFormat.format(item.rate).replaceAll('₹', ''),
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                        fontSize: 11,
                        fontFamily: 'Inter',
                        color: Colors.black,
                      ),
                    ),
                  ),
                  Expanded(
                    flex: 3,
                    child: Text(
                      _currencyFormat.format(item.amount).replaceAll('₹', ''),
                      textAlign: TextAlign.right,
                      style: const TextStyle(
                        fontSize: 11,
                        fontFamily: 'Inter',
                        color: Colors.black,
                      ),
                    ),
                  ),
                ],
              ),
            );
          }),
        ],
      );
  }

  Widget _buildDocumentTotalsSection(ChallanRow c) {
    // Saved figures, not recomputed: the challan stores what it was posted at.
    final subTotal = c.subtotal;
    final taxRows = _taxBreakdownFor(c);
    final total = c.amount;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            SizedBox(
              width: 250,
              child: Column(
                children: [
                  _buildTotalRow(
                    'Sub Total',
                    _currencyFormat.format(subTotal).replaceAll('₹', ''),
                  ),
                  // Larger gap separating Sub Total from the tax lines.
                  const SizedBox(height: 20),
                  for (final row in taxRows) ...[
                    _buildTotalRow(
                      row.key,
                      _currencyFormat.format(row.value).replaceAll('₹', ''),
                    ),
                    const SizedBox(height: 8),
                  ],
                  if (c.adjustment != 0) ...[
                    const SizedBox(height: 8),
                    _buildTotalRow(
                      'Adjustment',
                      _currencyFormat.format(c.adjustment).replaceAll('₹', ''),
                    ),
                  ],
                  const SizedBox(height: 12),
                  // Total on a grey band.
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    color: AppTheme.bgLight,
                    child: _buildTotalRow(
                      'Total',
                      _currencyFormat.format(total).replaceAll('₹', ''),
                      isBold: true,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        // Amount in words — right-aligned under the total, like the reference.
        Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            SizedBox(
              width: 360,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Total In Words: ',
                    style: TextStyle(
                      fontFamily: 'Inter',
                      fontSize: 11,
                      color: Colors.black,
                    ),
                  ),
                  Expanded(
                    child: Text(
                      'Indian Rupee ${indianAmountInWords(total)}',
                      style: const TextStyle(
                        fontFamily: 'Inter',
                        fontSize: 11,
                        fontStyle: FontStyle.italic,
                        fontWeight: FontWeight.w700,
                        color: Colors.black,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        const SizedBox(height: 40),
        // Authorized signature — bottom-left, with an inline underline.
        Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            const Text(
              'Authorized Signature ',
              style: TextStyle(
                fontFamily: 'Inter',
                fontSize: 11,
                color: Colors.black,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              width: 220,
              height: 1,
              color: Colors.black,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildTotalRow(String label, String value, {bool isBold = false}) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(
          label,
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: 13,
            fontWeight: isBold ? FontWeight.bold : FontWeight.w500,
            color: Colors.black,
          ),
        ),
        Text(
          value,
          style: TextStyle(
            fontFamily: 'Inter',
            fontSize: 13,
            fontWeight: isBold ? FontWeight.bold : FontWeight.w500,
            color: Colors.black,
          ),
        ),
      ],
    );
  }
}

// ─── Bulk Update Status Dialog ───────────────────────────────────────────────

class _BulkUpdateStatusDialog extends StatefulWidget {
  final int selectedCount;

  const _BulkUpdateStatusDialog({required this.selectedCount});

  @override
  State<_BulkUpdateStatusDialog> createState() =>
      _BulkUpdateStatusDialogState();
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
              items: const ['DELIVERED', 'RETURNED', 'DRAFT', 'OPEN'],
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
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(4),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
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
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(4),
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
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

// Folded corner status ribbon — matches the sales order overview PDF ribbon.
/// Toolbar button that raises a white pill with a light border on hover (or
/// while [active], e.g. its menu is open) — matching the Sales Order list.
class _HoverTabButton extends StatefulWidget {
  const _HoverTabButton({
    required this.child,
    required this.onTap,
    this.active = false,
  });

  final Widget child;
  final VoidCallback onTap;
  final bool active;

  @override
  State<_HoverTabButton> createState() => _HoverTabButtonState();
}

class _HoverTabButtonState extends State<_HoverTabButton> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final raised = _isHovered || widget.active;
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      cursor: SystemMouseCursors.click,
      child: GestureDetector(
        onTap: widget.onTap,
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 100),
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: raised ? Colors.white : Colors.transparent,
            border: Border.all(
              color: raised ? AppTheme.borderColor : Colors.transparent,
            ),
            borderRadius: BorderRadius.circular(4),
          ),
          child: widget.child,
        ),
      ),
    );
  }
}

class _PdfCornerRibbon extends StatelessWidget {
  final String label;
  final Color color;

  const _PdfCornerRibbon({required this.label, required this.color});

  @override
  Widget build(BuildContext context) {
    const double size = 110;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        children: [
          CustomPaint(
            size: const Size(size, size),
            painter: _CornerFoldPainter(color: color),
          ),
          Positioned(
            top: 24,
            left: -32,
            child: Transform.rotate(
              angle: -math.pi / 4,
              child: Container(
                width: 170,
                height: 30,
                decoration: BoxDecoration(
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black.withValues(alpha: 0.25),
                      blurRadius: 10,
                      offset: const Offset(0, 4),
                    ),
                  ],
                ),
              ),
            ),
          ),
          Positioned(
            top: 22,
            left: -34,
            child: Transform.rotate(
              angle: -math.pi / 4,
              child: Container(
                width: 170,
                height: 30,
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      color,
                      HSLColor.fromColor(color)
                          .withLightness(
                            (HSLColor.fromColor(color).lightness * 0.85).clamp(
                              0.0,
                              1.0,
                            ),
                          )
                          .toColor(),
                    ],
                  ),
                ),
                alignment: Alignment.center,
                padding: const EdgeInsets.only(bottom: 1),
                child: Text(
                  label.toUpperCase(),
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 9,
                    fontWeight: FontWeight.w900,
                    letterSpacing: 1.8,
                    shadows: [
                      Shadow(
                        color: Colors.black45,
                        offset: Offset(0, 1),
                        blurRadius: 2,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _CornerFoldPainter extends CustomPainter {
  final Color color;
  _CornerFoldPainter({required this.color});

  @override
  void paint(Canvas canvas, Size size) {
    final darkColor = HSLColor.fromColor(color)
        .withLightness(
          (HSLColor.fromColor(color).lightness * 0.45).clamp(0.0, 1.0),
        )
        .toColor();

    final paint = Paint()..color = darkColor;

    final path = Path()
      ..moveTo(72, 0)
      ..lineTo(84, 0)
      ..lineTo(72, 12)
      ..close()
      ..moveTo(0, 72)
      ..lineTo(0, 84)
      ..lineTo(12, 72)
      ..close();

    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _MatrixRainPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFF10B981).withValues(alpha: 0.15)
      ..strokeWidth = 1.0;

    final random = math.Random(42);
    for (double x = 10; x < size.width; x += 15) {
      double startY = random.nextDouble() * size.height;
      for (double y = startY; y < size.height; y += 10) {
        if (random.nextBool()) {
          canvas.drawLine(Offset(x, y), Offset(x, y + 4), paint);
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

class _DashedBorderPainter extends CustomPainter {
  final Color color;
  final double strokeWidth;
  final double gap;
  final double dashLength;
  final double borderRadius;

  _DashedBorderPainter({
    required this.color,
    this.strokeWidth = 1.0,
    this.gap = 4.0,
    this.dashLength = 6.0,
    this.borderRadius = 4.0,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = strokeWidth
      ..style = PaintingStyle.stroke;

    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(0, 0, size.width, size.height),
          Radius.circular(borderRadius),
        ),
      );

    final dashedPath = Path();
    double distance = 0.0;
    for (final metric in path.computeMetrics()) {
      while (distance < metric.length) {
        dashedPath.addPath(
          metric.extractPath(distance, distance + dashLength),
          Offset.zero,
        );
        distance += dashLength + gap;
      }
    }
    canvas.drawPath(dashedPath, paint);
  }

  @override
  bool shouldRepaint(covariant _DashedBorderPainter oldDelegate) {
    return oldDelegate.color != color ||
        oldDelegate.strokeWidth != strokeWidth ||
        oldDelegate.gap != gap ||
        oldDelegate.dashLength != dashLength ||
        oldDelegate.borderRadius != borderRadius;
  }
}
