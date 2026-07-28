import 'package:flutter/material.dart';
import 'package:file_picker/file_picker.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zerpai_erp/shared/utils/zerpai_toast.dart';

import 'package:lucide_icons/lucide_icons.dart';
import 'package:intl/intl.dart';
import 'package:go_router/go_router.dart';
import 'package:zerpai_erp/core/theme/app_theme.dart';
import 'package:zerpai_erp/core/logging/app_logger.dart';
import 'package:zerpai_erp/core/routing/app_routes.dart';
import 'package:zerpai_erp/shared/services/storage_service.dart';
import 'package:zerpai_erp/shared/widgets/skeleton.dart';
import 'package:zerpai_erp/shared/widgets/z_button.dart';
import 'package:zerpai_erp/shared/widgets/inputs/custom_text_field.dart';
import 'package:zerpai_erp/shared/widgets/inputs/dropdown_input.dart';
import 'package:zerpai_erp/shared/widgets/inputs/zerpai_date_picker.dart';
import 'package:zerpai_erp/modules/items/items/controllers/items_controller.dart';
import 'package:zerpai_erp/modules/items/items/models/item_model.dart';
import 'package:zerpai_erp/modules/items/items/models/tax_rate_model.dart';
import 'package:zerpai_erp/modules/inventory/models/warehouse_model.dart';
import 'package:zerpai_erp/modules/pricelists/pricelist/models/pricelist_model.dart';
import 'package:zerpai_erp/modules/pricelists/pricelist/providers/pricelist_provider.dart';
import 'package:zerpai_erp/modules/inventory/providers/warehouse_provider.dart';
import 'package:zerpai_erp/modules/sales/delivery_challans/data/models/delivery_challan_model.dart';
import 'package:zerpai_erp/modules/sales/delivery_challans/providers/delivery_challans_provider.dart';
import 'package:zerpai_erp/modules/sales/customers/presentation/widgets/customer_address_panel.dart';
import 'package:zerpai_erp/modules/sales/customers/presentation/widgets/customer_gst_treatment_row.dart';
import 'package:zerpai_erp/modules/sales/customers/presentation/widgets/customer_sidebar.dart';
import 'package:zerpai_erp/shared/widgets/inputs/z_tooltip.dart';
import 'package:zerpai_erp/shared/widgets/dialogs/advanced_customer_search_modal.dart';
import 'package:zerpai_erp/shared/utils/org_scope_resolver.dart';
import 'package:zerpai_erp/modules/sales/customers/data/models/sales_customer_model.dart';
import 'package:zerpai_erp/modules/sales/customers/presentation/pages/sales_customer_create.dart';
import 'package:zerpai_erp/modules/sales/sales_orders/controllers/sales_order_controller.dart';
import 'package:zerpai_erp/shared/widgets/dialogs/bulk_items_dialog.dart';

// ---------------------------------------------------------------------------
// Local models
// ---------------------------------------------------------------------------

class _ChallanItem {
  /// The picked product (`products` table via [itemsControllerProvider]).
  Item? item;

  /// The picked tax rate (`tax_rates`); null means non-taxable.
  TaxRate? taxRate;
  final TextEditingController qtyController;
  final TextEditingController rateController;
  final TextEditingController discountController;
  String discountType = '%';
  String? selectedTax;
  String reportingTagAdgf = 'None';
  String reportingTagShedule = 'None';
  String reportingTagAdvanced = 'None';

  _ChallanItem({
    String qty = '1.00',
    String rate = '0.00',
    String discount = '0',
    String? tax,
  }) : qtyController = TextEditingController(text: qty),
       rateController = TextEditingController(text: rate),
       discountController = TextEditingController(text: discount),
       selectedTax = tax;

  void dispose() {
    qtyController.dispose();
    rateController.dispose();
    discountController.dispose();
  }

  double get computedAmount {
    final qty = double.tryParse(qtyController.text) ?? 0;
    final rate = double.tryParse(rateController.text) ?? 0;
    final disc = double.tryParse(discountController.text) ?? 0;
    final base = qty * rate;
    if (discountType == '₹') {
      return base - disc;
    }
    return base - (base * disc / 100);
  }
}

const List<String> _challanTypes = [
  'Job Work',
  'Supply of Liquid Gas',
  'Supply on Approval',
  'Others',
];

/// Tax rates render as "GST18 [18%]".
String _taxLabel(TaxRate t) =>
    '${t.taxName} [${t.taxRate.toStringAsFixed(t.taxRate.truncateToDouble() == t.taxRate ? 0 : 2)}%]';

const List<String> _discountTypeOptions = ['%', '₹'];

const double _qtyColumnWidth = 80;
const double _rateColumnWidth = 96;
const double _discountColumnWidth = 96;
const double _taxColumnWidth = 150;
const double _amountColumnWidth = 90;

const String _taxSelectionTooltipMessage =
    'Tax can only be applied to an item after choosing a customer. '
    'Please select a customer from the Customer Name drop-down.';
const String _adjustmentTooltipMessage =
    'Add any other +/- or -ve charges that need to be applied to adjust '
    'the total amount of the transaction Eg. +10 or -10.';

const List<String> _reportingTagAdgfOptions = ['None', 'ADGF 1', 'ADGF 2'];

const List<String> _reportingTagSheduleOptions = [
  'None',
  'Schedule 1',
  'Schedule 2',
];

const List<String> _reportingTagAdvancedOptions = [
  'None',
  'Advanced Tag 1',
  'Advanced Tag 2',
];

// ---------------------------------------------------------------------------
// Page widget
// ---------------------------------------------------------------------------

class DeliveryChallansCreatePage extends ConsumerStatefulWidget {
  const DeliveryChallansCreatePage({super.key});

  @override
  ConsumerState<DeliveryChallansCreatePage> createState() =>
      _DeliveryChallansCreatePageState();
}

class _DeliveryChallansCreatePageState
    extends ConsumerState<DeliveryChallansCreatePage> {
  // Form state
  SalesCustomer? _selectedCustomer;
  bool _showCustomerDetailsPanel = false;
  bool _showNewCustomerPanel = false;
  final ScrollController _scrollController = ScrollController();
  bool _isFormAtTop = true;

  bool _autoGenerateChallanNumber = true;
  String _challanNumberPrefix = 'DC-';
  String _nextChallanNumber = '00010';
  bool _restartFiscalYear = false;
  String? _singleUseChallanNumber;
  bool _isHandlingChallanNumberPrompt = false;
  final FocusNode _challanNumberFocusNode = FocusNode();
  late final TextEditingController _challanNumberController =
      TextEditingController(text: 'DC-00010');
  final TextEditingController _referenceController = TextEditingController();
  final TextEditingController _challanDateController = TextEditingController();
  final GlobalKey _challanDateKey = GlobalKey();
  DateTime _challanDate = DateTime.now();

  String? _challanType;

  /// Selected warehouse (`warehouses`); required — `warehouse_id` is NOT NULL.
  Warehouse? _selectedWarehouse;

  /// Optional price list (`price_lists`); `price_list_id` is nullable.
  PriceList? _selectedPriceList;
  bool _hideAllAdditionalInformation = false;
  final MenuController _bulkActionsMenuController = MenuController();
  int? _reportingTagsOpenIndex;
  final List<LayerLink> _reportingTagLayerLinks = [LayerLink()];
  OverlayEntry? _reportingTagsOverlayEntry;
  String _reportingTagDraftAdgf = 'None';
  String _reportingTagDraftShedule = 'None';
  String _reportingTagDraftAdvanced = 'None';
  int? _hoveredItemRowIndex;
  int? _openItemMenuIndex;

  final List<_ChallanItem> _items = [_ChallanItem()];

  bool _isSaving = false;

  /// Latches true once the initial lookups have loaded, so the boot skeleton
  /// shows only on first open — a later refresh reveals inline loading in the
  /// dropdowns instead of flashing the whole skeleton again.
  bool _bootLoaded = false;
  final List<PlatformFile> _attachedFiles = [];
  bool _isUploadPopupOpen = false;

  // New controllers for bottom form fields and summary
  final TextEditingController _customerNotesController =
      TextEditingController();
  final TextEditingController _termsController = TextEditingController();
  final TextEditingController _adjustmentLabelController =
      TextEditingController(text: 'Adjustment');
  final TextEditingController _adjustmentValueController =
      TextEditingController(text: '');

  /// Customers come from the DB via [salesCustomersProvider] (GET /sales/customers).
  List<SalesCustomer> get _customers =>
      ref.read(salesCustomersProvider).valueOrNull ?? const <SalesCustomer>[];

  /// Warehouses for the active entity (`warehouses` table).
  List<Warehouse> get _warehouses =>
      ref.watch(warehousesProvider).valueOrNull ?? const <Warehouse>[];

  /// Tax rates loaded with the items lookups (`tax_rates` table).
  List<TaxRate> get _taxRates => ref.watch(itemsControllerProvider).taxRates;

  double get _subTotal {
    double sum = 0.0;
    for (final item in _items) {
      sum += item.computedAmount;
    }
    return sum;
  }

  double get _adjustment {
    return double.tryParse(_adjustmentValueController.text) ?? 0.0;
  }

  double get _total {
    return _subTotal + _adjustment;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.invalidate(salesCustomersProvider);
      ref.invalidate(warehousesProvider);
      // Tax rates live in the items lookups, which only load on demand.
      ref.read(itemsControllerProvider.notifier).loadLookupData();
      _loadNextChallanNumber();
    });
    _challanDateController.text = DateFormat('dd-MM-yyyy').format(_challanDate);
    _challanNumberFocusNode.addListener(_handleChallanNumberFocusChange);
    _scrollController.addListener(() {
      final atTop = _scrollController.offset < 10;
      if (atTop != _isFormAtTop) setState(() => _isFormAtTop = atTop);
    });
  }

  @override
  void dispose() {
    _removeReportingTagsOverlay();
    _challanNumberFocusNode
      ..removeListener(_handleChallanNumberFocusChange)
      ..dispose();
    _challanNumberController.dispose();
    _referenceController.dispose();
    _challanDateController.dispose();
    _scrollController.dispose();
    _customerNotesController.dispose();
    _termsController.dispose();
    _adjustmentLabelController.dispose();
    _adjustmentValueController.dispose();
    for (final item in _items) {
      item.dispose();
    }
    super.dispose();
  }

  void _addNewRow() {
    setState(() {
      _items.add(_ChallanItem(tax: 'Non-Taxable'));
      _reportingTagLayerLinks.add(LayerLink());
    });
  }

  _ChallanItem _duplicateItem(_ChallanItem source) {
    final item = _ChallanItem(
      qty: source.qtyController.text,
      rate: source.rateController.text,
      discount: source.discountController.text,
      tax: source.selectedTax,
    );
    item.item = source.item;
    item.discountType = source.discountType;
    item.reportingTagAdgf = source.reportingTagAdgf;
    item.reportingTagShedule = source.reportingTagShedule;
    item.reportingTagAdvanced = source.reportingTagAdvanced;
    return item;
  }

  void _insertRowAfter(int index) {
    setState(() {
      _items.insert(index + 1, _ChallanItem(tax: 'Non-Taxable'));
      _reportingTagLayerLinks.insert(index + 1, LayerLink());
    });
  }

  void _cloneRow(int index) {
    setState(() {
      _items.insert(index + 1, _duplicateItem(_items[index]));
      _reportingTagLayerLinks.insert(index + 1, LayerLink());
    });
  }

  void _reorderRows(int oldIndex, int newIndex) {
    setState(() {
      if (newIndex > oldIndex) {
        newIndex -= 1;
      }
      final movedItem = _items.removeAt(oldIndex);
      final movedLink = _reportingTagLayerLinks.removeAt(oldIndex);
      _items.insert(newIndex, movedItem);
      _reportingTagLayerLinks.insert(newIndex, movedLink);
      _removeReportingTagsOverlay();
      _reportingTagsOpenIndex = null;
      _hoveredItemRowIndex = null;
      _openItemMenuIndex = null;
    });
  }

  void _removeRow(int index) {
    if (_items.length > 1) {
      setState(() {
        _items[index].dispose();
        _items.removeAt(index);
        _reportingTagLayerLinks.removeAt(index);
        if (_reportingTagsOpenIndex == index) {
          _removeReportingTagsOverlay();
          _reportingTagsOpenIndex = null;
        } else if (_reportingTagsOpenIndex != null &&
            _reportingTagsOpenIndex! > index) {
          _reportingTagsOpenIndex = _reportingTagsOpenIndex! - 1;
        }
      });
    }
  }

  void _recalc() => setState(() {});

  void _openReportingTagsEditor(int index) {
    final item = _items[index];
    setState(() {
      _reportingTagsOpenIndex = index;
      _reportingTagDraftAdgf = item.reportingTagAdgf;
      _reportingTagDraftShedule = item.reportingTagShedule;
      _reportingTagDraftAdvanced = item.reportingTagAdvanced;
    });
    _showReportingTagsOverlay(index);
  }

  void _closeReportingTagsEditor() {
    _removeReportingTagsOverlay();
    setState(() => _reportingTagsOpenIndex = null);
  }

  void _saveReportingTagsEditor() {
    final index = _reportingTagsOpenIndex;
    if (index == null || index < 0 || index >= _items.length) return;

    setState(() {
      _items[index].reportingTagAdgf = _reportingTagDraftAdgf;
      _items[index].reportingTagShedule = _reportingTagDraftShedule;
      _items[index].reportingTagAdvanced = _reportingTagDraftAdvanced;
      _removeReportingTagsOverlay();
      _reportingTagsOpenIndex = null;
    });
  }

  void _showReportingTagsOverlay(int index) {
    _removeReportingTagsOverlay();
    final overlay = Overlay.of(context);

    _reportingTagsOverlayEntry = OverlayEntry(
      builder: (context) => Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.translucent,
              onTap: _closeReportingTagsEditor,
              child: const SizedBox.expand(),
            ),
          ),
          CompositedTransformFollower(
            link: _reportingTagLayerLinks[index],
            showWhenUnlinked: false,
            offset: const Offset(-4, 42),
            child: Material(
              color: Colors.transparent,
              child: _buildReportingTagsPopup(),
            ),
          ),
        ],
      ),
    );
    overlay.insert(_reportingTagsOverlayEntry!);
  }

  void _removeReportingTagsOverlay() {
    _reportingTagsOverlayEntry?.remove();
    _reportingTagsOverlayEntry = null;
  }

  /// Pulls the next number in the series so two challans can't collide.
  Future<void> _loadNextChallanNumber() async {
    if (!_autoGenerateChallanNumber) return;
    try {
      final result = await ref
          .read(deliveryChallanApiServiceProvider)
          .getNextNumber(prefix: _challanNumberPrefix);
      if (!mounted) return;
      setState(() {
        _nextChallanNumber = (result['nextNumber'] ?? 1).toString().padLeft(
              5,
              '0',
            );
        _challanNumberController.text =
            (result['formatted'] ?? _generatedChallanNumber).toString();
      });
    } catch (e) {
      AppLogger.warning(
        'Failed to load next challan number, keeping local value',
        error: e,
        module: 'delivery_challans',
      );
    }
  }

  /// The tax rate for a row; the picked rate wins, otherwise the product's own
  /// intra-state rate, otherwise non-taxable.
  TaxRate? _resolveTaxRate(_ChallanItem row) {
    if (row.taxRate != null) return row.taxRate;
    final intraStateTaxId = row.item?.intraStateTaxId;
    if (intraStateTaxId == null) return null;
    return _taxRates.where((t) => t.id == intraStateTaxId).firstOrNull;
  }

  /// Maps a row onto a `delivery_challan_items` row.
  DeliveryChallanItem _toChallanItem(_ChallanItem row, int lineNo) {
    final qty = double.tryParse(row.qtyController.text) ?? 0;
    final rate = double.tryParse(row.rateController.text) ?? 0;
    final discountValue = double.tryParse(row.discountController.text) ?? 0;
    final gross = qty * rate;
    final discountAmount = row.discountType == '₹'
        ? discountValue
        : gross * discountValue / 100;
    final taxable = gross - discountAmount;
    final tax = _resolveTaxRate(row);
    final taxPercentage = tax?.taxRate ?? 0;
    final taxAmount = taxable * taxPercentage / 100;

    return DeliveryChallanItem(
      productId: row.item!.id!,
      lineNo: lineNo,
      quantity: qty,
      rate: rate,
      discountType: row.discountType == '₹' ? 'amount' : 'percentage',
      discountValue: discountValue,
      discountAmount: discountAmount,
      taxId: tax?.id,
      taxPercentage: taxPercentage,
      taxableAmount: taxable,
      taxAmount: taxAmount,
      lineTotal: taxable + taxAmount,
      hsnCode: row.item?.hsnCode,
    );
  }

  /// Rows that can be saved: a product is required, everything else defaults.
  List<_ChallanItem> get _saveableRows =>
      _items.where((i) => i.item?.id != null).toList();

  String? _validateForSave() {
    if (_selectedCustomer == null) return 'Please select a customer';
    if (_selectedWarehouse == null) return 'Please select a warehouse';
    if (_challanType == null || _challanType!.isEmpty) {
      return 'Please select a challan type';
    }
    if (_challanNumberController.text.trim().isEmpty) {
      return 'Please enter a delivery challan number';
    }
    if (_saveableRows.isEmpty) return 'Please add at least one item';
    return null;
  }

  /// Pushes each attached file to storage and returns the rows to write to
  /// `delivery_challan_attachments`. Files without bytes are skipped — nothing
  /// can be uploaded for them.
  Future<List<DeliveryChallanAttachment>> _uploadAttachments() async {
    if (_attachedFiles.isEmpty) return const [];

    final storage = StorageService();
    final uploaded = <DeliveryChallanAttachment>[];

    for (final file in _attachedFiles) {
      if (file.bytes == null) {
        AppLogger.warning(
          'Skipping attachment with no bytes',
          module: 'delivery_challans',
          data: {'fileName': file.name},
        );
        continue;
      }

      final url = await storage.uploadDeliveryChallanAttachment(file);
      if (url == null) {
        throw Exception('Upload returned no URL for ${file.name}');
      }

      uploaded.add(
        DeliveryChallanAttachment(
          fileName: file.name,
          originalFileName: file.name,
          filePath: url,
          fileType: StorageService.mimeTypeForExtension(file.extension),
          fileSize: file.size,
        ),
      );
    }

    return uploaded;
  }

  Future<void> _saveAsDraft() async {
    final error = _validateForSave();
    if (error != null) {
      ZerpaiToast.error(context, error);
      return;
    }

    setState(() => _isSaving = true);

    // Attachments need the challan id, which only exists after the header is
    // written, so the files go to storage first and their metadata rides along
    // with the create call.
    final List<DeliveryChallanAttachment> attachments;
    try {
      attachments = await _uploadAttachments();
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ZerpaiToast.error(context, 'Failed to upload attachments: $e');
      return;
    }

    final rows = _saveableRows;
    final items = [
      for (var i = 0; i < rows.length; i++) _toChallanItem(rows[i], i + 1),
    ];
    final subtotal = items.fold<double>(0, (sum, i) => sum + i.taxableAmount);
    final taxTotal = items.fold<double>(0, (sum, i) => sum + i.taxAmount);

    final challan = DeliveryChallan(
      customerId: _selectedCustomer!.id,
      warehouseId: _selectedWarehouse!.id,
      challanNumber: _challanNumberController.text.trim(),
      challanDate: _challanDate,
      challanType: _challanType!,
      referenceNumber: _referenceController.text.trim(),
      priceListId: _selectedPriceList?.id,
      placeOfSupply: _selectedCustomer!.placeOfSupply,
      customerNotes: _customerNotesController.text.trim(),
      termsConditions: _termsController.text.trim(),
      subtotal: subtotal,
      taxTotal: taxTotal,
      adjustmentAmount: _adjustment,
      grandTotal: subtotal + taxTotal + _adjustment,
      status: 'draft',
      items: items,
      attachments: attachments,
    );

    try {
      await ref
          .read(deliveryChallanApiServiceProvider)
          .createChallan(challan);
      ref.invalidate(deliveryChallansProvider);
      if (!mounted) return;
      ZerpaiToast.success(context, 'Delivery challan saved');
      final orgId = resolveOrgSystemId(context);
      context.go('/$orgId${AppRoutes.salesDeliveryChallans}');
    } catch (e) {
      if (!mounted) return;
      setState(() => _isSaving = false);
      ZerpaiToast.error(context, 'Failed to save delivery challan: $e');
    }
  }

  void _handleRowMenuAction(int index, String value) {
    switch (value) {
      case 'toggle_additional_info':
        setState(() {
          _hideAllAdditionalInformation = !_hideAllAdditionalInformation;
        });
        break;
      case 'clone':
        _cloneRow(index);
        break;
      case 'insert_new_row':
        _insertRowAfter(index);
        break;
      case 'insert_items_in_bulk':
        _showAddItemsInBulkDialog();
        break;
    }
  }

  void _cancel() {
    final orgId = resolveOrgSystemId(context);
    context.go('/$orgId${AppRoutes.salesDeliveryChallans}');
  }

  String get _generatedChallanNumber =>
      '$_challanNumberPrefix$_nextChallanNumber';

  void _handleChallanNumberFocusChange() {
    if (_challanNumberFocusNode.hasFocus || _isHandlingChallanNumberPrompt) {
      return;
    }

    final typedNumber = _challanNumberController.text.trim();
    if (typedNumber.isEmpty || typedNumber == _generatedChallanNumber) {
      return;
    }

    _openChallanNumberPreferences(typedNumber: typedNumber);
  }

  Future<void> _openChallanNumberPreferences({String? typedNumber}) async {
    if (_isHandlingChallanNumberPrompt) {
      return;
    }

    _isHandlingChallanNumberPrompt = true;
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (context) => _ConfigureDeliveryChallanNumberPreferencesDialog(
        currentLocation: _selectedWarehouse?.name ?? '',
        currentSeries: 'Default Transaction Series',
        initialAutoGenerate: _autoGenerateChallanNumber,
        initialPrefix: _challanNumberPrefix,
        initialNextNumber: _nextChallanNumber,
        initialRestartFiscalYear: _restartFiscalYear,
        currentTypedNumber: typedNumber ?? _challanNumberController.text.trim(),
      ),
    );
    _isHandlingChallanNumberPrompt = false;

    if (!mounted || result == null) {
      return;
    }

    setState(() {
      final mode = result['mode'] as String? ?? 'auto';
      final returnedTypedNumber =
          (result['typedNumber'] as String?)?.trim() ?? '';
      final returnedPrefix =
          (result['prefix'] as String?)?.trim() ?? _challanNumberPrefix;
      final returnedNextNumber =
          (result['nextNumber'] as String?)?.trim() ?? _nextChallanNumber;
      final returnedRestartFiscalYear =
          result['restartFiscalYear'] as bool? ?? _restartFiscalYear;

      _challanNumberPrefix = returnedPrefix.isEmpty
          ? _challanNumberPrefix
          : returnedPrefix;
      _nextChallanNumber = returnedNextNumber.isEmpty
          ? _nextChallanNumber
          : returnedNextNumber;
      _restartFiscalYear = returnedRestartFiscalYear;

      switch (mode) {
        case 'manual':
          _autoGenerateChallanNumber = false;
          _singleUseChallanNumber = null;
          if (returnedTypedNumber.isNotEmpty) {
            _challanNumberController.text = returnedTypedNumber;
          }
          break;
        case 'single_use':
          _autoGenerateChallanNumber = true;
          _singleUseChallanNumber = returnedTypedNumber.isNotEmpty
              ? returnedTypedNumber
              : _challanNumberController.text.trim();
          _challanNumberController.text = _singleUseChallanNumber!;
          break;
        default:
          _autoGenerateChallanNumber = true;
          _singleUseChallanNumber = null;
          _challanNumberController.text = _generatedChallanNumber;
      }
    });
  }

  Future<void> _openAdvancedCustomerSearch() async {
    // The modal returns the chosen customer's display name, not the object.
    final name = await AdvancedCustomerSearchModal.show(
      context,
      customers: _customers,
    );
    if (!mounted || name == null) {
      return;
    }

    final match = _customers.where((c) => c.displayName == name).firstOrNull;
    if (match == null) return;

    setState(() {
      _selectedCustomer = match;
    });
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    // Show the loading shimmer until the lookups the form depends on have
    // arrived. Latched so a later provider refresh doesn't re-flash it.
    if (!_bootLoaded) {
      final ready = ref.watch(salesCustomersProvider).hasValue &&
          ref.watch(warehousesProvider).hasValue;
      if (!ready) {
        return const Scaffold(
          backgroundColor: Colors.white,
          body: DetailContentSkeleton(),
        );
      }
      _bootLoaded = true;
    }

    return Scaffold(
      backgroundColor: Colors.white,
      body: Stack(
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: SingleChildScrollView(
                  controller: _scrollController,
                  child: _buildBody(),
                ),
              ),
              _buildBottomActionsBar(),
            ],
          ),
          // Customer details slide-in panel. The sidebar draws its border and
          // shadow on its left edge, so it has to be pinned to the right.
          if (_showCustomerDetailsPanel && _selectedCustomer != null)
            Positioned(
              top: 0,
              right: 0,
              bottom: 0,
              child: CustomerDetailsSidebar(
                customer: _selectedCustomer!,
                onClose: () =>
                    setState(() => _showCustomerDetailsPanel = false),
              ),
            ),
          // Customer details tab button (Zoho-style right-edge button)
          if (!_showCustomerDetailsPanel && _selectedCustomer != null)
            Positioned(
              top: 122,
              right: 0,
              child: AnimatedOpacity(
                opacity: _isFormAtTop ? 1.0 : 0.0,
                duration: const Duration(milliseconds: 200),
                child: IgnorePointer(
                  ignoring: !_isFormAtTop,
                  child: GestureDetector(
                    onTap: () =>
                        setState(() => _showCustomerDetailsPanel = true),
                    child: Container(
                      height: 36,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      decoration: const BoxDecoration(
                        color: Color(0xFF2D3748),
                        borderRadius: BorderRadius.only(
                          topLeft: Radius.circular(6),
                          bottomLeft: Radius.circular(6),
                        ),
                      ),
                      alignment: Alignment.center,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            "${_selectedCustomer!.displayName.length > 14 ? '${_selectedCustomer!.displayName.substring(0, 14)}...' : _selectedCustomer!.displayName}'s Details",
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                              fontFamily: 'Inter',
                            ),
                          ),
                          const SizedBox(width: 8),
                          const Icon(
                            LucideIcons.chevronRight,
                            size: 14,
                            color: Colors.white,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          // New Customer overlay — the shared customer-create screen shown as
          // a modal panel over the challan form.
          if (_showNewCustomerPanel)
            Positioned.fill(
              child: ColoredBox(
                color: Colors.black54,
                child: Align(
                  alignment: Alignment.topCenter,
                  child: Padding(
                    padding: const EdgeInsets.only(
                      left: 80,
                      right: 80,
                      top: 0,
                      bottom: 32,
                    ),
                    child: Material(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      clipBehavior: Clip.antiAlias,
                      child: ConstrainedBox(
                        constraints: BoxConstraints(
                          maxWidth: 900,
                          maxHeight:
                              MediaQuery.of(context).size.height * 0.9,
                        ),
                        child: SalesCustomerCreateScreen(
                          showLayout: false,
                          onSaveSuccess: (newC) {
                            ref.invalidate(salesCustomersProvider);
                            setState(() {
                              _selectedCustomer = newC;
                              _showNewCustomerPanel = false;
                            });
                          },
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

  // ---------------------------------------------------------------------------
  // Body
  // ---------------------------------------------------------------------------

  Widget _buildBody() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildPageTitle(),
        _buildFormSection(),
        const SizedBox(height: 32),
        _buildTableTopBar(),
        const SizedBox(height: 16),
        _buildItemTable(),
        _buildAddRowBar(),
        const SizedBox(height: 16),
        _buildBottomSection(),
        const SizedBox(height: 80), // bottom padding for action bar
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Page title
  // ---------------------------------------------------------------------------

  Widget _buildPageTitle() {
    return Container(
      padding: const EdgeInsets.fromLTRB(56, 20, 56, 16),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          bottom: BorderSide(color: AppTheme.borderLight, width: 1),
        ),
      ),
      child: Row(
        children: [
          const Icon(LucideIcons.truck, size: 22, color: AppTheme.textPrimary),
          const SizedBox(width: 10),
          const Text(
            'New Delivery Challan',
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: AppTheme.textPrimary,
              fontFamily: 'Inter',
            ),
          ),
          const Spacer(),
          IconButton(
            onPressed: _cancel,
            icon: const Icon(
              LucideIcons.x,
              size: 20,
              color: AppTheme.textSecondary,
            ),
            tooltip: 'Close',
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Main form section — top banner (light) + body (white)
  // ---------------------------------------------------------------------------

  Widget _buildFormSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // ── Light-shade banner: Customer Name + Location ──────────────────────
        Container(
          color: AppTheme.bgLight, // #F9FAFB
          padding: const EdgeInsets.fromLTRB(56, 20, 440, 20),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // --- Customer Name ---
              _buildFormRow(
                label: 'Customer Name',
                required: true,
                child: _buildCustomerDropdown(),
              ),
              if (_selectedCustomer != null) ...[
                const SizedBox(height: 12),
                Padding(
                  padding: const EdgeInsets.only(left: 190),
                  child: _buildSelectedCustomerSummary(_selectedCustomer!),
                ),
              ],
              const SizedBox(height: 16),
            ],
          ),
        ),

        // ── Divider between banner and white body ─────────────────────────────
        const Divider(height: 1, thickness: 1, color: AppTheme.borderLight),

        // ── White section: Challan#, Reference, Date, Challan Type ────────────
        Container(
          color: Colors.white,
          padding: const EdgeInsets.fromLTRB(56, 24, 440, 24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // --- Delivery Challan # ---
              _buildFormRow(
                label: 'Delivery Challan#',
                required: true,
                child: Row(
                  children: [
                    SizedBox(
                      width: 300,
                      child: FormDropdown<String>(
                        value: 'Default Transaction Series',
                        items: const ['Default Transaction Series'],
                        onChanged: (_) {},
                        displayStringForValue: (v) => v,
                        height: 36,
                        showSearch: false,
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 200,
                      child: CustomTextField(
                        controller: _challanNumberController,
                        focusNode: _challanNumberFocusNode,
                        height: 36,
                        readOnly: false,
                        suffixWidget: InkWell(
                          onTap: () => _openChallanNumberPreferences(),
                          child: const Padding(
                            padding: EdgeInsets.symmetric(horizontal: 8),
                            child: Icon(
                              Icons.settings_outlined,
                              size: 18,
                              color: AppTheme.primaryBlue,
                            ),
                          ),
                        ),
                      ),
                    ),
                    if (_attachedFiles.isNotEmpty) ...[
                      const SizedBox(width: 32),
                      _buildAttachedFilesIndicator(),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 16),

              // --- Reference # ---
              _buildFormRow(
                label: 'Reference#',
                child: SizedBox(
                  width: 300,
                  child: CustomTextField(
                    controller: _referenceController,
                    height: 36,
                    hintText: '',
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // --- Delivery Challan Date ---
              _buildFormRow(
                label: 'Delivery Challan Date',
                required: true,
                child: SizedBox(
                  width: 300,
                  child: Container(
                    key: _challanDateKey,
                    child: CustomTextField(
                      controller: _challanDateController,
                      readOnly: true,
                      height: 36,
                      onTap: () async {
                        final picked = await ZerpaiDatePicker.show(
                          context,
                          initialDate: _challanDate,
                          targetKey: _challanDateKey,
                        );
                        if (picked == null) return;
                        setState(() {
                          _challanDate = picked;
                          _challanDateController.text = DateFormat(
                            'dd-MM-yyyy',
                          ).format(picked);
                        });
                      },
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 16),

              // --- Challan Type ---
              _buildFormRow(
                label: 'Challan Type',
                required: true,
                child: SizedBox(
                  width: 300,
                  child: FormDropdown<String>(
                    value: _challanType,
                    items: _challanTypes,
                    onChanged: (val) => setState(() => _challanType = val),
                    displayStringForValue: (v) => v,
                    hint: 'Choose a proper challan type.',
                    height: 36,
                    showSearch: false,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Customer dropdown with search icon button (matching reference image)
  // ---------------------------------------------------------------------------

  Widget _buildCustomerDropdown() {
    final customersAsync = ref.watch(salesCustomersProvider);
    final customers = customersAsync.valueOrNull ?? const <SalesCustomer>[];
    final hasError = customersAsync.hasError;

    return SizedBox(
      width: 516,
      child: Row(
        children: [
          Expanded(
            child: FormDropdown<SalesCustomer>(
              value: _selectedCustomer,
              items: customers,
              isLoading: customersAsync.isLoading,
              onChanged: (val) {
                setState(() => _selectedCustomer = val);
              },
              displayStringForValue: (c) => c.displayName,
              searchStringForValue: (c) =>
                  '${c.displayName} ${c.customerNumber ?? ''} ${c.email ?? ''} ${c.companyName ?? ''}',
              hint: hasError
                  ? 'Unable to load customers'
                  : (customersAsync.isLoading
                      ? 'Loading customers...'
                      : (customers.isEmpty
                          ? 'No customers found'
                          : 'Select or add a customer')),
              height: 36,
              showSearch: true,
              menuWidth: 516,
              itemHeight: 58,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              borderRadius: const BorderRadius.only(
                topLeft: Radius.circular(4),
                bottomLeft: Radius.circular(4),
              ),
              showRightBorder: false,
              // "+ New Customer" footer row
              showSettings: true,
              settingsLabel: 'New Customer',
              settingsIcon: Icons.add_circle_outline,
              onSettingsTap: () {
                setState(() {
                  _showNewCustomerPanel = true;
                });
              },
              itemBuilder: (customer, isSelected, isHovered) {
                // Colors
                final nameColor = isHovered
                    ? Colors.white
                    : (isSelected
                          ? AppTheme.primaryBlue
                          : AppTheme.textPrimary);
                final subColor = isHovered
                    ? Colors.white70
                    : AppTheme.textSecondary;
                final avatarBg = isHovered
                    ? Colors.white.withValues(alpha: 0.25)
                    : const Color(0xFFE5E7EB);
                final avatarTextColor = isHovered
                    ? Colors.white
                    : AppTheme.textSecondary;
                final initial = customer.displayName.isNotEmpty
                    ? customer.displayName[0].toUpperCase()
                    : '?';

                return Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 9,
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      // ── Circular avatar ──
                      Container(
                        width: 32,
                        height: 32,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: avatarBg,
                          shape: BoxShape.circle,
                        ),
                        child: Text(
                          initial,
                          style: TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: avatarTextColor,
                            fontFamily: 'Inter',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      // ── Two-line text ──
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            // Line 1: name  |  customer number
                            Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    customer.displayName,
                                    style: TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                      color: nameColor,
                                      fontFamily: 'Inter',
                                    ),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (customer.customerNumber != null) ...[
                                  Text(
                                    '  |  ',
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: subColor,
                                    ),
                                  ),
                                  Text(
                                    customer.customerNumber!,
                                    style: TextStyle(
                                      fontSize: 12,
                                      color: subColor,
                                      fontFamily: 'Inter',
                                    ),
                                  ),
                                ],
                              ],
                            ),
                            const SizedBox(height: 2),
                            // Line 2: email icon + email  |  company icon + code
                            Row(
                              children: [
                                if (customer.email != null) ...[
                                  Icon(
                                    Icons.email_outlined,
                                    size: 11,
                                    color: subColor,
                                  ),
                                  const SizedBox(width: 3),
                                  Flexible(
                                    child: Text(
                                      customer.email!,
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: subColor,
                                        fontFamily: 'Inter',
                                      ),
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                  ),
                                  if (customer.companyName != null)
                                    Text(
                                      '  |  ',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: subColor,
                                      ),
                                    ),
                                ],
                                if (customer.companyName != null) ...[
                                  Icon(
                                    Icons.business_outlined,
                                    size: 11,
                                    color: subColor,
                                  ),
                                  const SizedBox(width: 3),
                                  Text(
                                    customer.companyName!,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: subColor,
                                      fontFamily: 'Inter',
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          SizedBox(
            width: 36,
            height: 36,
            child: Material(
              color: const Color(0xFF21B476),
              borderRadius: const BorderRadius.only(
                topRight: Radius.circular(4),
                bottomRight: Radius.circular(4),
              ),
              child: InkWell(
                onTap: _openAdvancedCustomerSearch,
                borderRadius: const BorderRadius.only(
                  topRight: Radius.circular(4),
                  bottomRight: Radius.circular(4),
                ),
                child: const Center(
                  child: Icon(
                    LucideIcons.search,
                    size: 16,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------------------
  Widget _buildSelectedCustomerSummary(SalesCustomer customer) {
    return SizedBox(
      width: 540,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          CustomerAddressPanel(
            customer: customer,
            onCustomerChanged: (updated) =>
                setState(() => _selectedCustomer = updated),
          ),
          const SizedBox(height: 28),
          CustomerGstTreatmentRow(
            customer: customer,
            onCustomerChanged: (updated) =>
                setState(() => _selectedCustomer = updated),
          ),
        ],
      ),
    );
  }

  // Item table
  // ---------------------------------------------------------------------------

  Widget _buildItemTable() {
    return Container(
      margin: const EdgeInsets.fromLTRB(24, 0, 120, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // "Item Table" section title + Bulk Actions
          _buildItemTableTitleBar(),
          // Column headers
          _buildTableHeader(),
          // Item rows
          ReorderableListView.builder(
            padding: EdgeInsets.zero,
            shrinkWrap: true,
            physics: const NeverScrollableScrollPhysics(),
            buildDefaultDragHandles: false,
            itemCount: _items.length,
            onReorder: _reorderRows,
            proxyDecorator: (child, index, animation) {
              return Material(
                color: Colors.transparent,
                elevation: 0,
                child: child,
              );
            },
            itemBuilder: (ctx, i) {
              final children = <Widget>[_buildItemRow(i)];
              if (!_hideAllAdditionalInformation) {
                children.add(_buildReportingTagsRow(i));
              }
              return KeyedSubtree(
                key: ObjectKey(_items[i]),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: children,
                ),
              );
            },
          ),
        ],
      ),
    );
  }

  /// The "Item Table" label + ⟳ Bulk Actions button row
  Widget _buildItemTableTitleBar() {
    return Row(
      children: [
        const SizedBox(width: 32),
        Expanded(
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: const BoxDecoration(
              color: Color(0xFFF9FAFB),
              border: Border(
                top: BorderSide(color: AppTheme.borderLight, width: 1),
                left: BorderSide(color: AppTheme.borderLight, width: 1),
                right: BorderSide(color: AppTheme.borderLight, width: 1),
                bottom: BorderSide(color: AppTheme.borderLight, width: 1),
              ),
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(6),
                topRight: Radius.circular(6),
              ),
            ),
            child: Row(
              children: [
                const Text(
                  'Item Table',
                  style: TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                    fontFamily: 'Inter',
                  ),
                ),
                const Spacer(),
                MenuAnchor(
                  controller: _bulkActionsMenuController,
                  crossAxisUnconstrained: false,
                  alignmentOffset: const Offset(0, 10),
                  style: MenuStyle(
                    backgroundColor: const WidgetStatePropertyAll(Colors.white),
                    surfaceTintColor: const WidgetStatePropertyAll(
                      Colors.white,
                    ),
                    padding: const WidgetStatePropertyAll(EdgeInsets.all(4)),
                    elevation: const WidgetStatePropertyAll(10),
                    shadowColor: const WidgetStatePropertyAll(Colors.black26),
                    shape: WidgetStatePropertyAll(
                      RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                        side: const BorderSide(color: AppTheme.borderLight),
                      ),
                    ),
                  ),
                  builder: (context, controller, child) {
                    return InkWell(
                      onTap: () => controller.isOpen
                          ? controller.close()
                          : controller.open(),
                      borderRadius: BorderRadius.circular(4),
                      child: const Padding(
                        padding: EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 4,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              LucideIcons.checkCircle,
                              size: 14,
                              color: AppTheme.primaryBlue,
                            ),
                            SizedBox(width: 5),
                            Text(
                              'Bulk Actions',
                              style: TextStyle(
                                fontSize: 13,
                                color: AppTheme.primaryBlue,
                                fontWeight: FontWeight.w500,
                                fontFamily: 'Inter',
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                  menuChildren: [
                    MenuItemButton(
                      onPressed: () {
                        _bulkActionsMenuController.close();
                        setState(() {
                          _hideAllAdditionalInformation =
                              !_hideAllAdditionalInformation;
                        });
                      },
                      style: ButtonStyle(
                        padding: WidgetStateProperty.all(EdgeInsets.zero),
                        overlayColor: WidgetStatePropertyAll(
                          Colors.transparent,
                        ),
                        backgroundColor: WidgetStatePropertyAll(
                          Colors.transparent,
                        ),
                      ),
                      child: _BulkActionMenuItem(
                        label: _hideAllAdditionalInformation
                            ? 'Show All Additional Information'
                            : 'Hide All Additional Information',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 56),
      ],
    );
  }

  Widget _buildTableTopBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(56, 8, 120, 8),
      child: Row(
        children: [
          // Warehouse
          const Text(
            'Warehouse',
            style: TextStyle(
              fontSize: 12,
              color: AppTheme.textSecondary,
              fontFamily: 'Inter',
            ),
          ),
          const SizedBox(width: 8),
          SizedBox(
            width: 190,
            child: FormDropdown<Warehouse>(
              value: _selectedWarehouse,
              items: _warehouses,
              isLoading: ref.watch(warehousesProvider).isLoading,
              hint: _warehouses.isEmpty ? 'No warehouses' : 'Select warehouse',
              onChanged: (val) {
                if (val == null) return;
                setState(() => _selectedWarehouse = val);
              },
              displayStringForValue: (value) => value.name,
              searchStringForValue: (value) => '${value.name} ${value.code ?? ''}',
              height: 31,
              menuWidth: 190,
              itemHeight: 36,
              menuMaxHeight: 112,
              maxVisibleItems: 2,
              showSearch: true,
              showSettings: false,
              textStyle: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: AppTheme.textPrimary,
                fontFamily: 'Inter',
              ),
              padding: const EdgeInsets.symmetric(horizontal: 8),
              borderRadius: BorderRadius.circular(4),
              itemBuilder: (warehouse, isSelected, isHovered) {
                final isActive = isSelected || isHovered;
                return Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  child: Container(
                    height: 28,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: isActive ? AppTheme.primaryBlue : Colors.white,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            isSelected ? warehouse.name : '• ${warehouse.name}',
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: isSelected
                                  ? FontWeight.w600
                                  : FontWeight.w500,
                              color: isActive
                                  ? Colors.white
                                  : AppTheme.textPrimary,
                              fontFamily: 'Inter',
                            ),
                          ),
                        ),
                        if (isSelected)
                          const Icon(
                            Icons.check,
                            size: 14,
                            color: Colors.white,
                          ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
          Container(
            height: 16,
            width: 1,
            color: AppTheme.borderLight,
            margin: const EdgeInsets.symmetric(horizontal: 16),
          ),
          SizedBox(
            width: 198,
            child: FormDropdown<PriceList>(
              value: _selectedPriceList,
              items: ref.watch(activePriceListsProvider),
              hint: 'Select Price List',
              allowClear: true,
              onChanged: (val) {
                setState(() {
                  _selectedPriceList = val;
                  // Re-rate every picked row against the new list.
                  for (final row in _items) {
                    if (row.item != null) _applyRateForRow(row);
                  }
                });
                _recalc();
              },
              displayStringForValue: (value) => value.name,
              searchStringForValue: (value) => value.name,
              height: 34,
              menuWidth: 198,
              itemHeight: 36,
              menuMaxHeight: 188,
              maxVisibleItems: 3,
              showSearch: true,
              showSettings: false,
              textStyle: const TextStyle(
                fontSize: 12,
                color: AppTheme.textSecondary,
                fontFamily: 'Inter',
              ),
              padding: const EdgeInsets.symmetric(horizontal: 9),
              borderRadius: BorderRadius.circular(4),
              prefixWidget: const Icon(
                LucideIcons.fileText,
                size: 13,
                color: AppTheme.textSecondary,
              ),
              itemBuilder: (priceList, isSelected, isHovered) {
                final isActive = isSelected || isHovered;
                return Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  child: Container(
                    height: 28,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: isActive ? AppTheme.primaryBlue : Colors.white,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            priceList.name,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w500,
                              color: isActive
                                  ? Colors.white
                                  : AppTheme.textPrimary,
                              fontFamily: 'Inter',
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTableHeader() {
    return Row(
      children: [
        const SizedBox(width: 32),
        Expanded(
          child: Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(
                left: BorderSide(color: AppTheme.borderLight, width: 1),
                right: BorderSide(color: AppTheme.borderLight, width: 1),
                bottom: BorderSide(color: AppTheme.borderLight, width: 1),
              ),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.only(left: 8),
                    child: _tableHeaderCell(
                      'ITEM DETAILS',
                      align: TextAlign.left,
                    ),
                  ),
                ),
                _tableHeaderBox(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: const [
                      Text(
                        'QUANTITY',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textSecondary,
                          letterSpacing: 0.3,
                          fontFamily: 'Inter',
                        ),
                      ),
                    ],
                  ),
                  width: _qtyColumnWidth,
                ),
                _tableHeaderBox(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text(
                        'RATE',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textSecondary,
                          letterSpacing: 0.3,
                          fontFamily: 'Inter',
                        ),
                      ),
                      const SizedBox(width: 4),
                      Container(
                        width: 16,
                        height: 16,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          border: Border.all(color: AppTheme.borderLight),
                          borderRadius: BorderRadius.circular(3),
                        ),
                        child: const Icon(
                          LucideIcons.calculator,
                          size: 10,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                  width: _rateColumnWidth,
                ),
                _tableHeaderBox(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: const [
                      Text(
                        'DISCOUNT',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textSecondary,
                          letterSpacing: 0.3,
                          fontFamily: 'Inter',
                        ),
                      ),
                    ],
                  ),
                  width: _discountColumnWidth,
                ),
                _tableHeaderBox(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text(
                        'TAX',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textSecondary,
                          letterSpacing: 0.3,
                          fontFamily: 'Inter',
                        ),
                      ),
                      const SizedBox(width: 4),
                      const ZTooltip(
                        message: _taxSelectionTooltipMessage,
                        direction: ZTooltipDirection.bottom,
                        maxWidth: 280,
                        child: Icon(
                          LucideIcons.helpCircle,
                          size: 14,
                          color: AppTheme.textMuted,
                        ),
                      ),
                    ],
                  ),
                  width: _taxColumnWidth,
                ),
                _tableHeaderBox(
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: const [
                      Text(
                        'AMOUNT',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textSecondary,
                          letterSpacing: 0.3,
                          fontFamily: 'Inter',
                        ),
                      ),
                    ],
                  ),
                  width: _amountColumnWidth,
                ),
              ],
            ),
          ),
        ),
        const SizedBox(width: 56),
      ],
    );
  }

  Widget _tableHeaderCell(String text, {TextAlign align = TextAlign.right}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      child: Text(
        text,
        textAlign: align,
        style: const TextStyle(
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: AppTheme.textSecondary,
          letterSpacing: 0.3,
          fontFamily: 'Inter',
        ),
      ),
    );
  }

  Widget _tableHeaderBox({required Widget child, required double width}) {
    return Container(
      width: width,
      padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
      decoration: const BoxDecoration(
        border: Border(left: BorderSide(color: AppTheme.borderLight, width: 1)),
      ),
      child: child,
    );
  }

  /// Item picker for a row, backed by the `products` table via
  /// [itemsControllerProvider]. Picking an item pulls its selling price into
  /// the rate cell.
  Widget _buildItemDropdown(_ChallanItem row) {
    final itemsState = ref.watch(itemsControllerProvider);
    final products = itemsState.items;
    final isLoading = itemsState.isLoading || itemsState.isLoadingList;

    final String hint;
    if (itemsState.error != null) {
      hint = 'Unable to load items';
    } else if (isLoading) {
      hint = 'Loading items...';
    } else if (products.isEmpty) {
      hint = 'No items found';
    } else {
      hint = 'Type or click to select an item.';
    }

    return FormDropdown<Item>(
      value: row.item,
      items: products,
      isLoading: isLoading,
      onChanged: (val) {
        setState(() {
          row.item = val;
          _applyRateForRow(row);
        });
        _recalc();
      },
      displayStringForValue: (i) => i.productName,
      searchStringForValue: (i) =>
          '${i.productName} ${i.itemCode} ${i.sku ?? ''} ${i.hsnCode ?? ''}',
      hint: hint,
      height: 36,
      showSearch: true,
      hideBorderDefault: true,
      allowClear: true,
      iconSize: 0,
    );
  }

  Widget _buildItemRow(int index) {
    final item = _items[index];
    final showActions =
        _hoveredItemRowIndex == index || _openItemMenuIndex == index;
    return MouseRegion(
      onEnter: (_) => setState(() => _hoveredItemRowIndex = index),
      onExit: (_) {
        if (_hoveredItemRowIndex == index && _openItemMenuIndex != index) {
          setState(() => _hoveredItemRowIndex = null);
        }
      },
      child: Row(
        children: [
          SizedBox(
            width: 32,
            child: Center(
              child: ReorderableDragStartListener(
                index: index,
                child: const _RowDragHandle(),
              ),
            ),
          ),
          Expanded(
            child: Container(
              decoration: const BoxDecoration(
                border: Border(
                  left: BorderSide(color: AppTheme.borderLight, width: 1),
                  right: BorderSide(color: AppTheme.borderLight, width: 1),
                  bottom: BorderSide(color: AppTheme.borderLight, width: 1),
                ),
              ),
              child: IntrinsicHeight(
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Expanded(
                      child: Row(
                        children: [
                          Container(
                            width: 36,
                            alignment: Alignment.center,
                            child: Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                border: Border.all(color: AppTheme.borderLight),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: const Icon(
                                LucideIcons.image,
                                size: 14,
                                color: AppTheme.textMuted,
                              ),
                            ),
                          ),
                          Expanded(
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                                vertical: 6,
                              ),
                              child: _buildItemDropdown(item),
                            ),
                          ),
                        ],
                      ),
                    ),
                    _itemCell(
                      width: _qtyColumnWidth,
                      child: CustomTextField(
                        controller: item.qtyController,
                        height: 36,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        textAlign: TextAlign.center,
                        hideBorderDefault: true,
                        onChanged: (_) => _recalc(),
                      ),
                    ),
                    _itemCell(
                      width: _rateColumnWidth,
                      child: CustomTextField(
                        controller: item.rateController,
                        height: 36,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        textAlign: TextAlign.center,
                        hideBorderDefault: true,
                        onChanged: (_) => _recalc(),
                      ),
                    ),
                    _itemCell(
                      width: _discountColumnWidth,
                      child: Row(
                        children: [
                          Expanded(
                            child: CustomTextField(
                              controller: item.discountController,
                              height: 36,
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              textAlign: TextAlign.center,
                              hideBorderDefault: true,
                              onChanged: (_) => _recalc(),
                            ),
                          ),
                          const SizedBox(width: 4),
                          SizedBox(
                            width: 42,
                            child: FormDropdown<String>(
                              value: item.discountType,
                              items: _discountTypeOptions,
                              onChanged: (val) {
                                if (val == null) return;
                                setState(() => item.discountType = val);
                              },
                              displayStringForValue: (value) => value,
                              searchStringForValue: (value) => value,
                              showSearch: false,
                              showSettings: false,
                              height: 28,
                              menuWidth: 48,
                              itemHeight: 34,
                              maxVisibleItems: 2,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 4,
                              ),
                              borderRadius: BorderRadius.circular(4),
                              textStyle: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w500,
                                color: AppTheme.textPrimary,
                                fontFamily: 'Inter',
                              ),
                              itemBuilder: (value, isSelected, isHovered) {
                                return Center(
                                  child: Text(
                                    value,
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: isHovered
                                          ? Colors.white
                                          : AppTheme.textPrimary,
                                      fontFamily: 'Inter',
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                    _itemCell(
                      width: _taxColumnWidth,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 6,
                        ),
                        child: FormDropdown<TaxRate>(
                          value: item.taxRate,
                          items: _taxRates,
                          onChanged: (val) {
                            setState(() => item.taxRate = val);
                            _recalc();
                          },
                          displayStringForValue: _taxLabel,
                          searchStringForValue: _taxLabel,
                          hint: _taxRates.isEmpty
                              ? 'No taxes found'
                              : 'Select a Tax',
                          height: 36,
                          enabled: _selectedCustomer != null,
                          allowClear: true,
                          showSearch: true,
                          showSearchIcon: true,
                          forceDownward: true,
                          menuWidth: 236,
                          itemHeight: 36,
                          menuMaxHeight: 300,
                          maxVisibleItems: 7,
                          hideBorderDefault: false,
                          itemBuilder: (value, isSelected, isHovered) {
                            final showBlueState = isSelected || isHovered;
                            return Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 6,
                                vertical: 2,
                              ),
                              child: Container(
                                height: 32,
                                padding: const EdgeInsets.only(
                                  left: 18,
                                  right: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: showBlueState
                                      ? AppTheme.primaryBlue
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                alignment: Alignment.centerLeft,
                                child: Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        _taxLabel(value),
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: showBlueState
                                              ? Colors.white
                                              : AppTheme.textPrimary,
                                          fontFamily: 'Inter',
                                        ),
                                      ),
                                    ),
                                    if (isSelected)
                                      const Icon(
                                        Icons.check,
                                        size: 16,
                                        color: Colors.white,
                                      ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                    ),
                    _itemCell(
                      width: _amountColumnWidth,
                      child: Container(
                        height: 36,
                        alignment: Alignment.center,
                        child: Text(
                          item.computedAmount.toStringAsFixed(2),
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.textPrimary,
                            fontFamily: 'Inter',
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
          SizedBox(
            width: 56,
            child: AnimatedOpacity(
              opacity: showActions ? 1 : 0,
              duration: const Duration(milliseconds: 120),
              child: IgnorePointer(
                ignoring: !showActions,
                child: Row(
                  children: [
                    const SizedBox(width: 8),
                    Theme(
                      data: Theme.of(context).copyWith(
                        hoverColor: Colors.transparent,
                        splashColor: Colors.transparent,
                        highlightColor: Colors.transparent,
                      ),
                      child: PopupMenuButton<String>(
                        color: Colors.white,
                        surfaceTintColor: Colors.white,
                        elevation: 12,
                        shadowColor: const Color(0x220F172A),
                        offset: const Offset(-12, 22),
                        padding: EdgeInsets.zero,
                        menuPadding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 5,
                        ),
                        constraints: const BoxConstraints.tightFor(width: 214),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                          side: const BorderSide(
                            color: Color(0xFFE7ECF3),
                            width: 1,
                          ),
                        ),
                        onOpened: () =>
                            setState(() => _openItemMenuIndex = index),
                        onCanceled: () {
                          setState(() {
                            _openItemMenuIndex = null;
                            if (_hoveredItemRowIndex == index) {
                              _hoveredItemRowIndex = null;
                            }
                          });
                        },
                        onSelected: (value) {
                          setState(() => _openItemMenuIndex = null);
                          _handleRowMenuAction(index, value);
                        },
                        itemBuilder: (context) => [
                          PopupMenuItem<String>(
                            value: 'toggle_additional_info',
                            padding: EdgeInsets.zero,
                            height: 40,
                            child: _RowActionMenuItem(
                              label: _hideAllAdditionalInformation
                                  ? 'Show Additional Information'
                                  : 'Hide Additional Information',
                            ),
                          ),
                          const PopupMenuDivider(height: 1),
                          const PopupMenuItem<String>(
                            value: 'clone',
                            padding: EdgeInsets.zero,
                            height: 38,
                            child: _RowActionMenuItem(label: 'Clone'),
                          ),
                          const PopupMenuDivider(height: 1),
                          const PopupMenuItem<String>(
                            value: 'insert_new_row',
                            padding: EdgeInsets.zero,
                            height: 38,
                            child: _RowActionMenuItem(label: 'Insert New Row'),
                          ),
                          const PopupMenuDivider(height: 1),
                          const PopupMenuItem<String>(
                            value: 'insert_items_in_bulk',
                            padding: EdgeInsets.zero,
                            height: 38,
                            child: _RowActionMenuItem(
                              label: 'Insert Items in Bulk',
                            ),
                          ),
                        ],
                        child: Container(
                          width: 20,
                          height: 20,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            border: Border.all(
                              color: const Color(0xFFD9E2F1),
                              width: 1,
                            ),
                            boxShadow: const [
                              BoxShadow(
                                color: Color(0x120F172A),
                                blurRadius: 6,
                                offset: Offset(0, 2),
                              ),
                            ],
                          ),
                          child: const Icon(
                            Icons.more_horiz,
                            size: 12,
                            color: Color(0xFF64748B),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    InkWell(
                      onTap: () => _removeRow(index),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        width: 18,
                        height: 18,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          border: Border.all(
                            color: const Color(0xFFFCA5A5),
                            width: 1,
                          ),
                          shape: BoxShape.circle,
                        ),
                        child: const Icon(
                          Icons.close,
                          size: 10,
                          color: Color(0xFFEF4444),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _itemCell({required double width, required Widget child}) {
    return Container(
      width: width,
      decoration: const BoxDecoration(
        border: Border(left: BorderSide(color: AppTheme.borderLight, width: 1)),
      ),
      child: child,
    );
  }

  Widget _buildReportingTagsRow(int index) {
    final isLast = index == _items.length - 1;
    final isOpen = _reportingTagsOpenIndex == index;
    final rowWidget = Container(
      color: const Color(0xFFF9FAFB),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            height: 32,
            decoration: BoxDecoration(
              color: const Color(0xFFF9FAFB),
              border: Border(
                left: const BorderSide(color: AppTheme.borderLight, width: 1),
                right: const BorderSide(color: AppTheme.borderLight, width: 1),
                bottom: BorderSide(
                  color: isOpen ? Colors.transparent : AppTheme.borderLight,
                  width: 1,
                ),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: Container(
                    color: const Color(0xFFF9FAFB),
                    child: Row(
                      children: [
                        const SizedBox(width: 12),
                        CompositedTransformTarget(
                          link: _reportingTagLayerLinks[index],
                          child: InkWell(
                            onTap: () {
                              if (isOpen) {
                                _closeReportingTagsEditor();
                              } else {
                                _openReportingTagsEditor(index);
                              }
                            },
                            borderRadius: BorderRadius.circular(4),
                            child: Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  const Icon(
                                    LucideIcons.tag,
                                    size: 13,
                                    color: AppTheme.textPrimary,
                                  ),
                                  const SizedBox(width: 6),
                                  const Text(
                                    'Reporting Tags',
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: AppTheme.textPrimary,
                                      fontFamily: 'Inter',
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  Icon(
                                    isOpen
                                        ? LucideIcons.chevronUp
                                        : LucideIcons.chevronDown,
                                    size: 13,
                                    color: AppTheme.textPrimary,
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
                _itemCell(
                  width: _qtyColumnWidth,
                  child: const SizedBox.shrink(),
                ),
                _itemCell(
                  width: _rateColumnWidth,
                  child: const SizedBox.shrink(),
                ),
                _itemCell(
                  width: _discountColumnWidth,
                  child: const SizedBox.shrink(),
                ),
                _itemCell(
                  width: _taxColumnWidth,
                  child: const SizedBox.shrink(),
                ),
                _itemCell(
                  width: _amountColumnWidth,
                  child: const SizedBox.shrink(),
                ),
              ],
            ),
          ),
        ],
      ),
    );

    Widget innerWidget = rowWidget;
    if (isLast) {
      innerWidget = ClipRRect(
        borderRadius: const BorderRadius.only(
          bottomLeft: Radius.circular(5),
          bottomRight: Radius.circular(5),
        ),
        child: rowWidget,
      );
    }

    return Row(
      children: [
        const SizedBox(width: 32),
        Expanded(child: innerWidget),
        const SizedBox(width: 56),
      ],
    );
  }

  Widget _buildReportingTagsPopup() {
    return Stack(
      clipBehavior: Clip.none,
      children: [
        Container(
          width: 548,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: const Color(0xFFDDE3EE)),
            boxShadow: const [
              BoxShadow(
                color: Color(0x140F172A),
                blurRadius: 14,
                offset: Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Padding(
                padding: EdgeInsets.fromLTRB(18, 14, 18, 14),
                child: Text(
                  'Reporting Tags',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w500,
                    color: AppTheme.textPrimary,
                    fontFamily: 'Inter',
                  ),
                ),
              ),
              const Divider(
                height: 1,
                thickness: 1,
                color: AppTheme.borderLight,
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 26, 18, 0),
                child: Wrap(
                  spacing: 32,
                  runSpacing: 20,
                  children: [
                    _buildReportingTagField(
                      label: 'ADGF',
                      value: _reportingTagDraftAdgf,
                      items: _reportingTagAdgfOptions,
                      onChanged: (val) {
                        if (val == null) return;
                        setState(() => _reportingTagDraftAdgf = val);
                        _reportingTagsOverlayEntry?.markNeedsBuild();
                      },
                    ),
                    _buildReportingTagField(
                      label: 'shedule',
                      value: _reportingTagDraftShedule,
                      items: _reportingTagSheduleOptions,
                      onChanged: (val) {
                        if (val == null) return;
                        setState(() => _reportingTagDraftShedule = val);
                        _reportingTagsOverlayEntry?.markNeedsBuild();
                      },
                    ),
                    _buildReportingTagField(
                      label: 'demo adavced reporting tag',
                      value: _reportingTagDraftAdvanced,
                      items: _reportingTagAdvancedOptions,
                      onChanged: (val) {
                        if (val == null) return;
                        setState(() => _reportingTagDraftAdvanced = val);
                        _reportingTagsOverlayEntry?.markNeedsBuild();
                      },
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
                child: Row(
                  children: [
                    ElevatedButton(
                      onPressed: _saveReportingTagsEditor,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: const Color(0xFF21B476),
                        foregroundColor: Colors.white,
                        minimumSize: const Size(56, 34),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(5),
                        ),
                      ),
                      child: const Text(
                        'Save',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          fontFamily: 'Inter',
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton(
                      onPressed: _closeReportingTagsEditor,
                      style: OutlinedButton.styleFrom(
                        foregroundColor: AppTheme.textPrimary,
                        backgroundColor: Colors.white,
                        side: const BorderSide(color: AppTheme.borderLight),
                        minimumSize: const Size(66, 34),
                        padding: const EdgeInsets.symmetric(horizontal: 16),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(5),
                        ),
                      ),
                      child: const Text(
                        'Cancel',
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          fontFamily: 'Inter',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        Positioned(
          left: -14,
          top: 18,
          child: Container(
            width: 14,
            height: 36,
            decoration: const BoxDecoration(
              color: Color(0xFFEAF2FF),
              borderRadius: BorderRadius.only(
                topLeft: Radius.circular(6),
                bottomLeft: Radius.circular(6),
              ),
            ),
            alignment: Alignment.center,
            child: const Icon(
              LucideIcons.chevronLeft,
              size: 12,
              color: AppTheme.primaryBlue,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildReportingTagField({
    required String label,
    required String value,
    required List<String> items,
    required ValueChanged<String?> onChanged,
  }) {
    return SizedBox(
      width: 228,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              color: AppTheme.textPrimary,
              fontFamily: 'Inter',
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 8),
          FormDropdown<String>(
            value: value,
            items: items,
            onChanged: onChanged,
            height: 36,
            showSearch: false,
            textStyle: const TextStyle(
              fontSize: 13,
              color: AppTheme.textSecondary,
              fontFamily: 'Inter',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildAddRowBar() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(56, 10, 440, 10),
      child: Row(
        children: [
          _addRowButton(label: 'Add New Row', onTap: _addNewRow),
          const SizedBox(width: 16),
          _addRowButton(
            label: 'Add Items in Bulk',
            onTap: _showAddItemsInBulkDialog,
          ),
        ],
      ),
    );
  }

  Widget _addRowButton({required String label, required VoidCallback onTap}) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(4),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: const Color(0xFFF9FAFB),
          border: Border.all(color: const Color(0xFFE2E8F0)),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              decoration: const BoxDecoration(
                color: AppTheme.primaryBlueDark,
                shape: BoxShape.circle,
              ),
              padding: const EdgeInsets.all(1.5),
              child: const Icon(Icons.add, size: 10, color: Colors.white),
            ),
            const SizedBox(width: 8),
            Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                color: AppTheme.textPrimary,
                fontWeight: FontWeight.w500,
                fontFamily: 'Inter',
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Form row helper
  // ---------------------------------------------------------------------------

  Widget _buildFormRow({
    required String label,
    required Widget child,
    bool required = false,
    CrossAxisAlignment crossAxisAlignment = CrossAxisAlignment.center,
  }) {
    final bool isChallanType = label == 'Challan Type';
    final Color labelColor = required
        ? const Color(0xFFEF4444)
        : AppTheme.textPrimary;

    return Row(
      crossAxisAlignment: crossAxisAlignment,
      children: [
        SizedBox(
          width: 160,
          child: Padding(
            padding: EdgeInsets.only(
              top: crossAxisAlignment == CrossAxisAlignment.start ? 8 : 0,
            ),
            child: RichText(
              text: TextSpan(
                text: label,
                style: TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                  color: labelColor,
                  fontFamily: 'Inter',
                  decoration: isChallanType ? TextDecoration.underline : null,
                  decorationStyle: isChallanType
                      ? TextDecorationStyle.dotted
                      : null,
                  decorationColor: isChallanType ? labelColor : null,
                ),
                children: required
                    ? const [
                        TextSpan(
                          text: ' *',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            color: Color(0xFFDC2626),
                          ),
                        ),
                      ]
                    : [],
              ),
            ),
          ),
        ),
        const SizedBox(width: 16),
        Expanded(
          child: Align(alignment: Alignment.centerLeft, child: child),
        ),
      ],
    );
  }

  // ---------------------------------------------------------------------------
  // Bottom actions bar
  // ---------------------------------------------------------------------------

  Widget _buildBottomActionsBar() {
    return Container(
      height: 62,
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppTheme.borderLight, width: 1)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 56),
      child: Row(
        children: [
          ZButton.primary(
            label: 'Save as Draft',
            loading: _isSaving,
            onPressed: _isSaving ? null : _saveAsDraft,
          ),
          const SizedBox(width: 12),
          ZButton.secondary(label: 'Cancel', onPressed: _cancel),
          const Spacer(),
          // PDF Template label (matching reference)
          RichText(
            text: const TextSpan(
              style: TextStyle(
                fontSize: 13,
                color: AppTheme.textSecondary,
                fontFamily: 'Inter',
              ),
              children: [
                TextSpan(text: "PDF Template: 'Standard Template' "),
                TextSpan(
                  text: 'Change',
                  style: TextStyle(
                    color: AppTheme.primaryBlue,
                    fontWeight: FontWeight.w500,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }


  // ---------------------------------------------------------------------------
  // Bottom section: Notes, Summary, Terms, and Attachments
  // ---------------------------------------------------------------------------

  Widget _buildBottomSection() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(42, 22, 120, 28),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Left: Customer Notes
              Expanded(flex: 5, child: _buildCustomerNotes()),
              const SizedBox(width: 48),
              // Right: Summary Card
              Expanded(flex: 4, child: _buildSummaryCard()),
            ],
          ),
          const SizedBox(height: 30),
          Container(
            width: double.infinity,
            constraints: const BoxConstraints(minHeight: 186),
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 22),
            decoration: BoxDecoration(
              color: const Color(0xFFF9FAFB),
              border: Border.all(color: const Color(0xFFE5E7EB)),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(flex: 5, child: _buildTermsAndConditions()),
                Container(
                  width: 1,
                  height: 122,
                  color: const Color(0xFFE5E7EB),
                  margin: const EdgeInsets.symmetric(horizontal: 18),
                ),
                Expanded(flex: 3, child: _buildAttachFilesSection()),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCustomerNotes() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Customer Notes',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w500,
            color: AppTheme.textPrimary,
            fontFamily: 'Inter',
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _customerNotesController,
          maxLines: 5,
          style: const TextStyle(
            fontSize: 14,
            color: AppTheme.textPrimary,
            fontFamily: 'Inter',
          ),
          decoration: InputDecoration(
            hintText: 'Enter any notes to be displayed in your transaction',
            hintStyle: const TextStyle(
              fontSize: 13,
              color: AppTheme.textSecondary,
              fontFamily: 'Inter',
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 14,
            ),
            filled: true,
            fillColor: Colors.white,
            enabledBorder: OutlineInputBorder(
              borderSide: const BorderSide(
                color: AppTheme.borderLight,
                width: 1,
              ),
              borderRadius: BorderRadius.circular(4),
            ),
            focusedBorder: OutlineInputBorder(
              borderSide: const BorderSide(
                color: AppTheme.primaryBlue,
                width: 1,
              ),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildTermsAndConditions() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Terms & Conditions',
          style: TextStyle(
            fontSize: 16,
            fontWeight: FontWeight.w500,
            color: AppTheme.textPrimary,
            fontFamily: 'Inter',
          ),
        ),
        const SizedBox(height: 10),
        TextField(
          controller: _termsController,
          maxLines: 5,
          style: const TextStyle(
            fontSize: 14,
            color: AppTheme.textPrimary,
            fontFamily: 'Inter',
          ),
          decoration: InputDecoration(
            hintText:
                'Enter the terms and conditions of your business to be displayed in your transaction',
            hintStyle: const TextStyle(
              fontSize: 13,
              color: AppTheme.textSecondary,
              fontFamily: 'Inter',
            ),
            contentPadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 14,
            ),
            filled: true,
            fillColor: Colors.white,
            enabledBorder: OutlineInputBorder(
              borderSide: const BorderSide(
                color: AppTheme.borderLight,
                width: 1,
              ),
              borderRadius: BorderRadius.circular(4),
            ),
            focusedBorder: OutlineInputBorder(
              borderSide: const BorderSide(
                color: AppTheme.primaryBlue,
                width: 1,
              ),
              borderRadius: BorderRadius.circular(4),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildAttachedFilesIndicator() {
    return Container(
      width: 160,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: const Color(0xFFDDE3EE)),
        borderRadius: BorderRadius.circular(8),
        boxShadow: const [
          BoxShadow(
            color: Color(0x080F172A),
            blurRadius: 6,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Padding(
            padding: EdgeInsets.only(top: 2),
            child: Icon(
              LucideIcons.paperclip,
              size: 14,
              color: AppTheme.primaryBlue,
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Files attached',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: AppTheme.textPrimary,
                  fontFamily: 'Inter',
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '(${_attachedFiles.length})',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  color: AppTheme.textSecondary,
                  fontFamily: 'Inter',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildSummaryCard() {
    final subTotalStr = _subTotal.toStringAsFixed(2);
    final adjStr = _adjustment.toStringAsFixed(2);
    final totalStr = _total.toStringAsFixed(2);

    return Container(
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: const Color(0xFFF9FAFB),
        border: Border.all(color: const Color(0xFFEFF1F5), width: 1),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Sub Total
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Sub Total',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.textPrimary,
                  fontFamily: 'Inter',
                ),
              ),
              Text(
                subTotalStr,
                style: const TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                  fontFamily: 'Inter',
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          // Adjustment
          LayoutBuilder(
            builder: (context, constraints) {
              final isCompact = constraints.maxWidth < 420;
              final labelField = Container(
                width: isCompact ? double.infinity : 110,
                height: 38,
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: AppTheme.borderLight),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: TextField(
                  controller: _adjustmentLabelController,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppTheme.textPrimary,
                    fontFamily: 'Inter',
                  ),
                  decoration: const InputDecoration(
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 10,
                    ),
                    border: InputBorder.none,
                    isDense: true,
                  ),
                ),
              );

              final valueField = Container(
                width: isCompact ? double.infinity : 84,
                height: 38,
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: AppTheme.borderLight),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: TextField(
                  controller: _adjustmentValueController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                    signed: true,
                  ),
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    fontSize: 13,
                    color: AppTheme.textPrimary,
                    fontFamily: 'Inter',
                  ),
                  onChanged: (_) => _recalc(),
                  decoration: const InputDecoration(
                    contentPadding: EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 10,
                    ),
                    border: InputBorder.none,
                    isDense: true,
                  ),
                ),
              );

              if (isCompact) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text(
                          'Adjustment',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w500,
                            color: AppTheme.textPrimary,
                            fontFamily: 'Inter',
                          ),
                        ),
                        const Spacer(),
                        Text(
                          adjStr,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.textPrimary,
                            fontFamily: 'Inter',
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    labelField,
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        Expanded(child: valueField),
                        const SizedBox(width: 8),
                        const ZTooltip(
                          message: _adjustmentTooltipMessage,
                          direction: ZTooltipDirection.bottom,
                          maxWidth: 280,
                          child: Icon(
                            LucideIcons.helpCircle,
                            size: 14,
                            color: AppTheme.textMuted,
                          ),
                        ),
                      ],
                    ),
                  ],
                );
              }

              return Row(
                children: [
                  const Text(
                    'Adjustment',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w500,
                      color: AppTheme.textPrimary,
                      fontFamily: 'Inter',
                    ),
                  ),
                  const Spacer(),
                  labelField,
                  const SizedBox(width: 8),
                  valueField,
                  const SizedBox(width: 8),
                  const ZTooltip(
                    message: _adjustmentTooltipMessage,
                    direction: ZTooltipDirection.bottom,
                    maxWidth: 280,
                    child: Icon(
                      LucideIcons.helpCircle,
                      size: 14,
                      color: AppTheme.textMuted,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Flexible(
                    child: Text(
                      adjStr,
                      textAlign: TextAlign.right,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.textPrimary,
                        fontFamily: 'Inter',
                      ),
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 22),
          // Round Off
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Round Off',
                style: TextStyle(
                  fontSize: 15,
                  color: AppTheme.textPrimary,
                  fontFamily: 'Inter',
                ),
              ),
              const Text(
                '0.00',
                style: TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w500,
                  color: AppTheme.textPrimary,
                  fontFamily: 'Inter',
                ),
              ),
            ],
          ),
          const SizedBox(height: 30),
          // Total
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Text(
                'Total ( \u20B9 )',
                style: TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                  fontFamily: 'Inter',
                ),
              ),
              Text(
                totalStr,
                style: const TextStyle(
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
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

  Future<void> _pickFiles() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: ['pdf', 'jpg', 'jpeg', 'png'],
      allowMultiple: true,
      withData: true,
    );

    if (!mounted || result == null || result.files.isEmpty) return;

    final remaining = 5 - _attachedFiles.length;
    if (remaining <= 0) {
      if (mounted) {
        ZerpaiToast.error(context, 'Maximum 5 files allowed');
      }
      return;
    }

    final toAdd = result.files.take(remaining).toList();
    setState(() {
      _attachedFiles.addAll(toAdd);
    });
  }

  void _handleUploadOption(String value) {
    if (value == 'desktop') {
      _pickFiles();
    } else if (value == 'documents') {
      _showDocumentsSelectionDialog();
    }
  }

  /// "Attach From Documents" would link an existing document record, but there
  /// is no documents store to pick from yet, so the option is surfaced as
  /// unavailable rather than attaching files that cannot be saved.
  void _showDocumentsSelectionDialog() {
    ZerpaiToast.info(
      context,
      'Attaching from Documents is not available yet',
    );
  }

  Widget _buildAttachFilesSection() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const Text(
          'Attach File(s) to Delivery Challan',
          style: TextStyle(
            fontSize: 12,
            color: AppTheme.textSecondary,
            fontFamily: 'Inter',
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Theme(
              data: Theme.of(context).copyWith(
                hoverColor: Colors.transparent,
                splashColor: Colors.transparent,
              ),
              child: PopupMenuButton<String>(
                color: Colors.white,
                surfaceTintColor: Colors.white,
                elevation: 4,
                shadowColor: Colors.black.withValues(alpha: 0.15),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(8),
                  side: const BorderSide(color: Color(0xFFEFF1F5), width: 1),
                ),
                offset: const Offset(0, 40),
                onOpened: () => setState(() => _isUploadPopupOpen = true),
                onCanceled: () => setState(() => _isUploadPopupOpen = false),
                onSelected: (val) {
                  setState(() => _isUploadPopupOpen = false);
                  _handleUploadOption(val);
                },
                padding: EdgeInsets.zero,
                itemBuilder: (context) => [
                  PopupMenuItem<String>(
                    value: 'desktop',
                    padding: EdgeInsets.zero,
                    height: 40,
                    child: const _UploadPopupItem(
                      label: 'Attach From Desktop',
                      icon: LucideIcons.monitor,
                    ),
                  ),
                  PopupMenuItem<String>(
                    value: 'documents',
                    padding: EdgeInsets.zero,
                    height: 40,
                    child: const _UploadPopupItem(
                      label: 'Attach From Documents',
                      icon: LucideIcons.fileText,
                    ),
                  ),
                ],
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(color: const Color(0xFFD1D5DB)),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        LucideIcons.upload,
                        size: 14,
                        color: AppTheme.textSecondary,
                      ),
                      const SizedBox(width: 6),
                      const Text(
                        'Upload File',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.textPrimary,
                          fontFamily: 'Inter',
                        ),
                      ),
                      const SizedBox(width: 6),
                      Icon(
                        _isUploadPopupOpen
                            ? Icons.keyboard_arrow_up
                            : Icons.keyboard_arrow_down,
                        size: 14,
                        color: AppTheme.textSecondary,
                      ),
                    ],
                  ),
                ),
              ),
            ),
            if (_attachedFiles.isNotEmpty) ...[
              const SizedBox(width: 6),
              Container(
                height: 30,
                padding: const EdgeInsets.symmetric(horizontal: 8),
                decoration: BoxDecoration(
                  color: const Color(0xFF3B82F6),
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(
                      LucideIcons.paperclip,
                      size: 12,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 2),
                    Text(
                      '${_attachedFiles.length}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                        fontFamily: 'Inter',
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
        const SizedBox(height: 6),
        const Text(
          'You can upload a maximum of 5 files, 10MB each',
          style: TextStyle(
            fontSize: 11,
            color: AppTheme.textSecondary,
            fontFamily: 'Inter',
          ),
        ),
      ],
    );
  }

  /// Opens the shared [BulkItemsDialog] over the real product list, and appends
  /// a row per picked item.
  Future<void> _showAddItemsInBulkDialog() async {
    final products = ref
        .read(itemsControllerProvider)
        .items
        .where((p) => p.id != null)
        .toList();
    if (products.isEmpty) {
      ZerpaiToast.error(context, 'No items available to add');
      return;
    }

    await showDialog<void>(
      context: context,
      barrierDismissible: true,
      builder: (dialogContext) => BulkItemsDialog(
        products: products,
        onItemsSelected: (selected) {
          if (!mounted || selected.isEmpty) return;
          _applyBulkItems(selected);
        },
      ),
    );
  }

  void _applyBulkItems(Map<Item, int> selected) {
    setState(() {
      // Drop the untouched starter row so bulk picks don't leave a blank line.
      final firstRowIsEmpty =
          _items.length == 1 &&
          _items[0].item == null &&
          _items[0].qtyController.text == '1.00' &&
          _items[0].rateController.text == '0.00' &&
          _items[0].discountController.text == '0';

      if (firstRowIsEmpty) {
        _items[0].dispose();
        _items.clear();
      }

      for (final entry in selected.entries) {
        final product = entry.key;
        final newItem = _ChallanItem(qty: entry.value.toStringAsFixed(2));
        newItem.item = product;
        newItem.taxRate = _taxRateForProduct(product);
        // Same rate resolution as picking the item in the table.
        _applyRateForRow(newItem);
        _items.add(newItem);
        _reportingTagLayerLinks.add(LayerLink());
      }
    });
    _recalc();
  }

  /// The product's rate for a challan line: `selling_price` when the product
  /// has one, otherwise `cost_price`. Most products carry only a cost price,
  /// so without the fallback the rate column would sit at 0.00.
  double _baseRateForProduct(Item product) =>
      (product.sellingPrice ?? product.costPrice ?? 0).toDouble();

  /// Writes the rate for [row] from its product: the selected price list wins
  /// when it covers the item, otherwise the product's own rate.
  void _applyRateForRow(_ChallanItem row) {
    final product = row.item;
    if (product == null) {
      row.rateController.text = '0.00';
      return;
    }

    row.rateController.text = _rateFromPriceList(
      product,
      _baseRateForProduct(product),
      row,
    ).toStringAsFixed(2);
  }

  double _rateFromPriceList(Item product, double baseRate, _ChallanItem row) {
    final priceList = _selectedPriceList;
    if (priceList == null || product.id == null) return baseRate;

    // An individual-items list only prices the items it names; anything else
    // stays on the product's own rate.
    final itemIncluded =
        priceList.priceListType != 'individual_items' ||
        (priceList.itemRates?.any(
              (r) =>
                  r.itemId == product.id ||
                  (r.itemName != null &&
                      r.itemName!.toLowerCase() ==
                          product.productName.toLowerCase()),
            ) ??
            false);
    if (!itemIncluded) return baseRate;

    final qty = double.tryParse(row.qtyController.text) ?? 1;
    return priceList.calculatePrice(
      product.id!,
      baseRate,
      quantity: qty,
      productName: product.productName,
    );
  }

  /// A product's own intra-state tax rate, so bulk-added rows arrive taxed the
  /// same as ones picked in the table.
  TaxRate? _taxRateForProduct(Item product) {
    final taxId = product.intraStateTaxId;
    if (taxId == null) return null;
    return _taxRates.where((t) => t.id == taxId).firstOrNull;
  }
}

class _UploadPopupItem extends StatefulWidget {
  final String label;
  final IconData icon;

  const _UploadPopupItem({required this.label, required this.icon});

  @override
  State<_UploadPopupItem> createState() => _UploadPopupItemState();
}

class _UploadPopupItemState extends State<_UploadPopupItem> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final active = _isHovered;
    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: Container(
        width: 240,
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        decoration: BoxDecoration(
          color: active ? AppTheme.primaryBlue : Colors.white,
        ),
        child: Row(
          children: [
            Icon(
              widget.icon,
              size: 15,
              color: active ? Colors.white : AppTheme.textSecondary,
            ),
            const SizedBox(width: 10),
            Text(
              widget.label,
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w500,
                color: active ? Colors.white : AppTheme.textPrimary,
                fontFamily: 'Inter',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
class _BulkActionMenuItem extends StatelessWidget {
  final String label;

  const _BulkActionMenuItem({required this.label});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 230,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        color: AppTheme.primaryBlue,
        borderRadius: BorderRadius.circular(6),
        boxShadow: const [
          BoxShadow(
            color: Color(0x1A2563EB),
            blurRadius: 8,
            offset: Offset(0, 2),
          ),
        ],
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 13,
          fontWeight: FontWeight.w500,
          color: Colors.white,
          fontFamily: 'Inter',
        ),
      ),
    );
  }
}

// Add Items in Bulk Dialog
// ---------------------------------------------------------------------------

class _BulkItem {
  final String name;
  final double rate;
  _BulkItem(this.name, this.rate);
}

class _AddItemsInBulkDialog extends StatefulWidget {
  final List<String> existingTaxOptions;
  const _AddItemsInBulkDialog({Key? key, required this.existingTaxOptions})
    : super(key: key);

  @override
  State<_AddItemsInBulkDialog> createState() => _AddItemsInBulkDialogState();
}

class _AddItemsInBulkDialogState extends State<_AddItemsInBulkDialog> {
  final List<_BulkItem> _allItems = [
    _BulkItem('BATCH TARCK ITEM', 200.0),
    _BulkItem('BATCH TRACK 2', 115.0),
    _BulkItem('BATCH TRACK 3', 123.0),
    _BulkItem('BIN TRACK ITEMS', 200.0),
    _BulkItem('BIN2', 1112.0),
    _BulkItem('demo composit item 1', 238.0),
    _BulkItem('dolo', 200.0),
    _BulkItem('ITEM 11', 45.0),
    _BulkItem('Item A', 100.0),
    _BulkItem('Item B', 150.0),
    _BulkItem('Item C', 250.0),
    _BulkItem('Item D', 300.0),
  ];

  String _searchQuery = '';
  String _selectedCategory = 'All';
  final Map<_BulkItem, TextEditingController> _selectedItems = {};
  bool _includeSubCategories = true;

  @override
  void dispose() {
    for (var controller in _selectedItems.values) {
      controller.dispose();
    }
    super.dispose();
  }

  void _toggleSelection(_BulkItem item) {
    setState(() {
      if (_selectedItems.containsKey(item)) {
        _selectedItems[item]!.dispose();
        _selectedItems.remove(item);
      } else {
        _selectedItems[item] = TextEditingController(text: '1.00');
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final filteredItems = _allItems.where((item) {
      final matchesSearch = item.name.toLowerCase().contains(
        _searchQuery.toLowerCase(),
      );
      if (!matchesSearch) return false;

      if (_selectedCategory == 'Batch') {
        return item.name.startsWith('BATCH');
      } else if (_selectedCategory == 'Bin') {
        return item.name.startsWith('BIN');
      }
      return true;
    }).toList();

    double totalQty = 0;
    for (var controller in _selectedItems.values) {
      final val = double.tryParse(controller.text) ?? 0;
      totalQty += val;
    }

    return Dialog(
      alignment: Alignment.topCenter,
      insetPadding: const EdgeInsets.only(
        top: 0,
        left: 40,
        right: 40,
        bottom: 40,
      ),
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: const BorderSide(color: AppTheme.borderLight),
      ),
      clipBehavior: Clip.antiAlias,
      child: Container(
        width: 840,
        height: 540,
        child: Column(
          children: [
            Container(
              height: 52,
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(
                  bottom: BorderSide(color: AppTheme.borderLight, width: 1),
                ),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Add Items in Bulk',
                    style: TextStyle(
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                      fontFamily: 'Inter',
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(
                      LucideIcons.x,
                      size: 20,
                      color: Color(0xFFEF4444),
                    ),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                ],
              ),
            ),
            Expanded(
              child: Row(
                children: [
                  Expanded(
                    flex: 11,
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Theme(
                                data: Theme.of(context).copyWith(
                                  hoverColor: Colors.transparent,
                                  splashColor: Colors.transparent,
                                ),
                                child: PopupMenuButton<String>(
                                  color: Colors.white,
                                  surfaceTintColor: Colors.white,
                                  elevation: 4,
                                  shadowColor: Colors.black.withValues(
                                    alpha: 0.15,
                                  ),
                                  shape: RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8),
                                    side: const BorderSide(
                                      color: Color(0xFFEFF1F5),
                                      width: 1,
                                    ),
                                  ),
                                  onSelected: (val) {
                                    setState(() {
                                      _selectedCategory = val;
                                    });
                                  },
                                  itemBuilder: (context) => [
                                    const PopupMenuItem<String>(
                                      value: 'All',
                                      child: Text('All Categories'),
                                    ),
                                    const PopupMenuItem<String>(
                                      value: 'Batch',
                                      child: Text('Batch Tracked'),
                                    ),
                                    const PopupMenuItem<String>(
                                      value: 'Bin',
                                      child: Text('Bin Tracked'),
                                    ),
                                  ],
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 6,
                                    ),
                                    decoration: BoxDecoration(
                                      border: Border.all(
                                        color: const Color(0xFFD1D5DB),
                                      ),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          LucideIcons.filter,
                                          size: 14,
                                          color: AppTheme.primaryBlue,
                                        ),
                                        const SizedBox(width: 6),
                                        Text(
                                          _selectedCategory == 'All'
                                              ? 'Category'
                                              : _selectedCategory,
                                          style: const TextStyle(
                                            fontSize: 13,
                                            fontWeight: FontWeight.w500,
                                            color: AppTheme.textPrimary,
                                            fontFamily: 'Inter',
                                          ),
                                        ),
                                        const SizedBox(width: 4),
                                        const Icon(
                                          Icons.arrow_drop_down,
                                          size: 16,
                                          color: AppTheme.textSecondary,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 16),
                              Row(
                                children: [
                                  SizedBox(
                                    width: 20,
                                    height: 20,
                                    child: Checkbox(
                                      value: _includeSubCategories,
                                      activeColor: AppTheme.primaryBlue,
                                      onChanged: (val) => setState(
                                        () => _includeSubCategories =
                                            val ?? false,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  const Text(
                                    'Include sub-categories',
                                    style: TextStyle(
                                      fontSize: 13,
                                      color: AppTheme.textPrimary,
                                      fontFamily: 'Inter',
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          CustomTextField(
                            hintText:
                                'Type to search or scan the barcode of the item',
                            prefixWidget: const Icon(
                              LucideIcons.search,
                              size: 16,
                              color: AppTheme.textSecondary,
                            ),
                            height: 36,
                            onChanged: (val) =>
                                setState(() => _searchQuery = val),
                          ),
                          const SizedBox(height: 16),
                          Expanded(
                            child: Container(
                              decoration: BoxDecoration(
                                border: Border.all(color: AppTheme.borderLight),
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: ListView.builder(
                                itemCount: filteredItems.length,
                                itemBuilder: (ctx, idx) {
                                  final item = filteredItems[idx];
                                  final isSelected = _selectedItems.containsKey(
                                    item,
                                  );
                                  return _BulkItemTile(
                                    item: item,
                                    isSelected: isSelected,
                                    onTap: () => _toggleSelection(item),
                                  );
                                },
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  Container(width: 1, color: AppTheme.borderLight),
                  Expanded(
                    flex: 9,
                    child: Container(
                      color: Colors.white,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 16,
                            ),
                            decoration: const BoxDecoration(
                              border: Border(
                                bottom: BorderSide(
                                  color: AppTheme.borderLight,
                                  width: 1,
                                ),
                              ),
                            ),
                            child: Row(
                              children: [
                                const Text(
                                  'Selected Items',
                                  style: TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                    color: AppTheme.textPrimary,
                                    fontFamily: 'Inter',
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF3F4F6),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Text(
                                    '${_selectedItems.length}',
                                    style: const TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: AppTheme.textSecondary,
                                      fontFamily: 'Inter',
                                    ),
                                  ),
                                ),
                                const Spacer(),
                                Text(
                                  'Total Quantity: ${totalQty.toStringAsFixed(2).replaceAll(RegExp(r'\.00$'), '')}',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                    color: AppTheme.textSecondary,
                                    fontFamily: 'Inter',
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Expanded(
                            child: _selectedItems.isEmpty
                                ? const Center(
                                    child: Padding(
                                      padding: EdgeInsets.all(20),
                                      child: Text(
                                        'Click the item names from the left pane to select them',
                                        style: TextStyle(
                                          fontSize: 13,
                                          color: AppTheme.textSecondary,
                                          fontFamily: 'Inter',
                                        ),
                                        textAlign: TextAlign.center,
                                      ),
                                    ),
                                  )
                                : ListView(
                                    padding: const EdgeInsets.all(16),
                                    children: _selectedItems.entries.map((
                                      entry,
                                    ) {
                                      final item = entry.key;
                                      final controller = entry.value;
                                      return Container(
                                        margin: const EdgeInsets.only(
                                          bottom: 8,
                                        ),
                                        padding: const EdgeInsets.symmetric(
                                          horizontal: 12,
                                          vertical: 8,
                                        ),
                                        decoration: BoxDecoration(
                                          color: const Color(0xFFF9FAFB),
                                          border: Border.all(
                                            color: AppTheme.borderLight,
                                          ),
                                          borderRadius: BorderRadius.circular(
                                            4,
                                          ),
                                        ),
                                        child: Row(
                                          children: [
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                children: [
                                                  Text(
                                                    item.name,
                                                    style: const TextStyle(
                                                      fontSize: 13,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                      color:
                                                          AppTheme.textPrimary,
                                                      fontFamily: 'Inter',
                                                    ),
                                                  ),
                                                  const SizedBox(height: 2),
                                                  Text(
                                                    'Rate: \u20B9${item.rate.toStringAsFixed(2)}',
                                                    style: const TextStyle(
                                                      fontSize: 11,
                                                      color: AppTheme
                                                          .textSecondary,
                                                      fontFamily: 'Inter',
                                                    ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            const SizedBox(width: 12),
                                            Container(
                                              width: 70,
                                              height: 32,
                                              decoration: BoxDecoration(
                                                color: Colors.white,
                                                border: Border.all(
                                                  color: AppTheme.borderLight,
                                                ),
                                                borderRadius:
                                                    BorderRadius.circular(4),
                                              ),
                                              child: TextField(
                                                controller: controller,
                                                keyboardType:
                                                    const TextInputType.numberWithOptions(
                                                      decimal: true,
                                                    ),
                                                textAlign: TextAlign.right,
                                                style: const TextStyle(
                                                  fontSize: 12,
                                                  color: AppTheme.textPrimary,
                                                  fontFamily: 'Inter',
                                                ),
                                                onChanged: (_) =>
                                                    setState(() {}),
                                                decoration:
                                                    const InputDecoration(
                                                      contentPadding:
                                                          EdgeInsets.symmetric(
                                                            horizontal: 6,
                                                            vertical: 8,
                                                          ),
                                                      border: InputBorder.none,
                                                      isDense: true,
                                                    ),
                                              ),
                                            ),
                                            const SizedBox(width: 8),
                                            IconButton(
                                              onPressed: () =>
                                                  _toggleSelection(item),
                                              icon: const Icon(
                                                LucideIcons.trash2,
                                                size: 14,
                                                color: AppTheme.textSecondary,
                                              ),
                                              padding: EdgeInsets.zero,
                                              constraints:
                                                  const BoxConstraints(),
                                            ),
                                          ],
                                        ),
                                      );
                                    }).toList(),
                                  ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 20,
                              vertical: 16,
                            ),
                            decoration: const BoxDecoration(
                              border: Border(
                                top: BorderSide(
                                  color: AppTheme.borderLight,
                                  width: 1,
                                ),
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.end,
                              children: [
                                InkWell(
                                  onTap: () => Navigator.pop(context),
                                  borderRadius: BorderRadius.circular(4),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      border: Border.all(
                                        color: const Color(0xFFD1D5DB),
                                      ),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: const Text(
                                      'Cancel',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: AppTheme.textPrimary,
                                        fontFamily: 'Inter',
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                InkWell(
                                  onTap: () {
                                    if (_selectedItems.isNotEmpty) {
                                      final result = _selectedItems.entries.map(
                                        (entry) {
                                          return _SelectedBulkItemResult(
                                            name: entry.key.name,
                                            rate: entry.key.rate,
                                            qty: entry.value.text,
                                          );
                                        },
                                      ).toList();
                                      Navigator.pop(context, result);
                                    }
                                  },
                                  borderRadius: BorderRadius.circular(4),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 16,
                                      vertical: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFF10B981),
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: const Text(
                                      'Add Items',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: Colors.white,
                                        fontFamily: 'Inter',
                                      ),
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
          ],
        ),
      ),
    );
  }
}

class _SelectedBulkItemResult {
  final String name;
  final double rate;
  final String qty;
  _SelectedBulkItemResult({
    required this.name,
    required this.rate,
    required this.qty,
  });
}

class _RowActionMenuItem extends StatefulWidget {
  final String label;

  const _RowActionMenuItem({required this.label});

  @override
  State<_RowActionMenuItem> createState() => _RowActionMenuItemState();
}

class _RowActionMenuItemState extends State<_RowActionMenuItem> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    final isActive = _isHovered;

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 1, vertical: 1.5),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 120),
          width: 202,
          height: 30,
          alignment: Alignment.centerLeft,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: isActive ? AppTheme.primaryBlue : Colors.white,
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            widget.label,
            maxLines: 1,
            overflow: TextOverflow.visible,
            softWrap: false,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w500,
              color: isActive ? Colors.white : const Color(0xFF667085),
              fontFamily: 'Inter',
            ),
          ),
        ),
      ),
    );
  }
}

class _RowDragHandle extends StatelessWidget {
  const _RowDragHandle();

  @override
  Widget build(BuildContext context) {
    return MouseRegion(
      cursor: SystemMouseCursors.grab,
      child: SizedBox(
        width: 16,
        height: 22,
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: const [
            _RowDragHandleDots(),
            SizedBox(height: 2),
            _RowDragHandleDots(),
            SizedBox(height: 2),
            _RowDragHandleDots(),
          ],
        ),
      ),
    );
  }
}

class _RowDragHandleDots extends StatelessWidget {
  const _RowDragHandleDots();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: const [
        _RowDragHandleDot(),
        SizedBox(width: 2),
        _RowDragHandleDot(),
      ],
    );
  }
}

class _RowDragHandleDot extends StatelessWidget {
  const _RowDragHandleDot();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 3,
      height: 3,
      decoration: const BoxDecoration(
        color: Color(0xFFD1D5DB),
        shape: BoxShape.circle,
      ),
    );
  }
}

class _BulkItemTile extends StatefulWidget {
  final _BulkItem item;
  final bool isSelected;
  final VoidCallback onTap;

  const _BulkItemTile({
    Key? key,
    required this.item,
    required this.isSelected,
    required this.onTap,
  }) : super(key: key);

  @override
  State<_BulkItemTile> createState() => _BulkItemTileState();
}

class _BulkItemTileState extends State<_BulkItemTile> {
  bool _isHovered = false;

  @override
  Widget build(BuildContext context) {
    Color bg = Colors.white;
    if (widget.isSelected) {
      bg = const Color(0xFFEFF6FF);
    } else if (_isHovered) {
      bg = const Color(0xFFF3F4F6);
    }

    return MouseRegion(
      onEnter: (_) => setState(() => _isHovered = true),
      onExit: (_) => setState(() => _isHovered = false),
      child: InkWell(
        onTap: widget.onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: BoxDecoration(
            color: bg,
            border: const Border(
              bottom: BorderSide(color: AppTheme.borderLight, width: 1),
            ),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      widget.item.name,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: widget.isSelected
                            ? AppTheme.primaryBlue
                            : AppTheme.textPrimary,
                        fontFamily: 'Inter',
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Rate: \u20B9${widget.item.rate.toStringAsFixed(2)}',
                      style: const TextStyle(
                        fontSize: 11,
                        color: AppTheme.textSecondary,
                        fontFamily: 'Inter',
                      ),
                    ),
                  ],
                ),
              ),
              if (widget.isSelected)
                Container(
                  width: 20,
                  height: 20,
                  decoration: const BoxDecoration(
                    color: Color(0xFFCBD5E1),
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(Icons.check, size: 12, color: Colors.white),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Configure Delivery Challan Number Preferences Dialog
// ---------------------------------------------------------------------------

class _ConfigureDeliveryChallanNumberPreferencesDialog extends StatefulWidget {
  final String currentLocation;
  final String currentSeries;
  final bool initialAutoGenerate;
  final String initialPrefix;
  final String initialNextNumber;
  final bool initialRestartFiscalYear;
  final String currentTypedNumber;

  const _ConfigureDeliveryChallanNumberPreferencesDialog({
    Key? key,
    required this.currentLocation,
    required this.currentSeries,
    required this.initialAutoGenerate,
    required this.initialPrefix,
    required this.initialNextNumber,
    required this.initialRestartFiscalYear,
    required this.currentTypedNumber,
  }) : super(key: key);

  @override
  State<_ConfigureDeliveryChallanNumberPreferencesDialog> createState() =>
      __ConfigureDeliveryChallanNumberPreferencesDialogState();
}

class __ConfigureDeliveryChallanNumberPreferencesDialogState
    extends State<_ConfigureDeliveryChallanNumberPreferencesDialog> {
  late String _selectedMode;
  late final TextEditingController _prefixController;
  late final TextEditingController _nextNumberController;
  late bool _restartFiscalYear;

  String get _generatedNumber =>
      '${widget.initialPrefix}${widget.initialNextNumber}';

  bool get _hasEditedCurrentNumber =>
      widget.currentTypedNumber.trim().isNotEmpty &&
      widget.currentTypedNumber.trim() != _generatedNumber;

  @override
  void initState() {
    super.initState();
    _prefixController = TextEditingController(text: widget.initialPrefix);
    _nextNumberController = TextEditingController(text: widget.initialNextNumber);
    _restartFiscalYear = widget.initialRestartFiscalYear;
    if (widget.initialAutoGenerate && _hasEditedCurrentNumber) {
      _selectedMode = 'single_use';
    } else {
      _selectedMode = widget.initialAutoGenerate ? 'auto' : 'manual';
    }
  }

  @override
  void dispose() {
    _prefixController.dispose();
    _nextNumberController.dispose();
    super.dispose();
  }

  Widget _buildModeOption({
    required String value,
    required String label,
    Widget? trailing,
  }) {
    return InkWell(
      onTap: () => setState(() => _selectedMode = value),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Radio<String>(
              value: value,
              groupValue: _selectedMode,
              activeColor: AppTheme.primaryBlue,
              onChanged: (val) {
                if (val == null) return;
                setState(() => _selectedMode = val);
              },
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: Text(
                        label,
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w500,
                          color: AppTheme.textPrimary,
                          fontFamily: 'Inter',
                          height: 1.45,
                        ),
                      ),
                    ),
                    if (trailing != null) ...[
                      const SizedBox(width: 6),
                      Padding(
                        padding: const EdgeInsets.only(top: 1),
                        child: trailing,
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGeneratedNumberFields() {
    return Padding(
      padding: const EdgeInsets.only(left: 38, top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              SizedBox(
                width: 206,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Prefix',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: AppTheme.textSecondary,
                        fontFamily: 'Inter',
                      ),
                    ),
                    const SizedBox(height: 6),
                    CustomTextField(
                      controller: _prefixController,
                      height: 34,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 16),
              SizedBox(
                width: 228,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Next Number',
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: AppTheme.textSecondary,
                        fontFamily: 'Inter',
                      ),
                    ),
                    const SizedBox(height: 6),
                    CustomTextField(
                      controller: _nextNumberController,
                      height: 34,
                      keyboardType: TextInputType.number,
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Checkbox(
                value: _restartFiscalYear,
                activeColor: AppTheme.primaryBlue,
                onChanged: (value) {
                  if (value == null) return;
                  setState(() => _restartFiscalYear = value);
                },
              ),
              const Expanded(
                child: Padding(
                  padding: EdgeInsets.only(top: 12),
                  child: Text(
                    'Restart numbering for delivery challans at the start of each fiscal year.',
                    style: TextStyle(
                      fontSize: 12,
                      color: AppTheme.textPrimary,
                      fontFamily: 'Inter',
                      height: 1.35,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildEditedNumberBody() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Your delivery challan numbers are set on auto-generate mode to save your time. Are you sure about changing this setting?',
          style: TextStyle(
            fontSize: 13,
            color: AppTheme.textSecondary,
            fontFamily: 'Inter',
            height: 1.4,
          ),
        ),
        const SizedBox(height: 16),
        _buildModeOption(
          value: 'auto',
          label: 'Continue auto-generating delivery challan numbers',
          trailing: const ZTooltip(
            message:
                'Delivery challan numbers will be generated automatically.',
          ),
        ),
        const SizedBox(height: 6),
        _buildModeOption(
          value: 'manual',
          label: 'Enter delivery challan numbers manually',
        ),
        const SizedBox(height: 6),
        _buildModeOption(
          value: 'single_use',
          label:
              "Enter the delivery challan number '${widget.currentTypedNumber}' for this delivery challan but resume auto-generating delivery challan numbers from the next delivery challan.",
        ),
      ],
    );
  }

  Widget _buildUnchangedNumberBody() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const Text(
          'Your delivery challan numbers are set on auto-generate mode to save your time. Are you sure about changing this setting?',
          style: TextStyle(
            fontSize: 13,
            color: AppTheme.textSecondary,
            fontFamily: 'Inter',
            height: 1.4,
          ),
        ),
        const SizedBox(height: 16),
        _buildModeOption(
          value: 'auto',
          label: 'Continue auto-generating delivery challan numbers',
          trailing: const ZTooltip(
            message:
                'Delivery challan numbers will be generated automatically.',
          ),
        ),
        if (_selectedMode == 'auto') _buildGeneratedNumberFields(),
        const SizedBox(height: 6),
        _buildModeOption(
          value: 'manual',
          label: 'Enter delivery challan numbers manually',
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Dialog(
      alignment: Alignment.topCenter,
      insetPadding: const EdgeInsets.only(
        top: 0,
        left: 40,
        right: 40,
        bottom: 40,
      ),
      backgroundColor: Colors.white,
      surfaceTintColor: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: const BorderSide(color: AppTheme.borderLight),
      ),
      clipBehavior: Clip.antiAlias,
      child: Container(
        width: 580,
        color: Colors.white,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Header bar
            Container(
              height: 52,
              decoration: const BoxDecoration(
                color: Color(0xFFF9FAFB),
                border: Border(
                  bottom: BorderSide(color: AppTheme.borderLight, width: 1),
                ),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Configure Delivery Challan# Preferences',
                    style: TextStyle(
                      fontSize: 15,
                      fontWeight: FontWeight.w700,
                      color: AppTheme.textPrimary,
                      fontFamily: 'Inter',
                    ),
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(
                      LucideIcons.x,
                      size: 20,
                      color: Color(0xFFEF4444),
                    ),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                ],
              ),
            ),

            // Body
            Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Location',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.textSecondary,
                                fontFamily: 'Inter',
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              widget.currentLocation,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.textPrimary,
                                fontFamily: 'Inter',
                              ),
                            ),
                          ],
                        ),
                      ),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Text(
                              'Associated Series',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.textSecondary,
                                fontFamily: 'Inter',
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              widget.currentSeries,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.textPrimary,
                                fontFamily: 'Inter',
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Divider(color: AppTheme.borderLight, height: 1),
                  const SizedBox(height: 16),

                  if (_hasEditedCurrentNumber)
                    _buildEditedNumberBody()
                  else
                    _buildUnchangedNumberBody(),

                  const SizedBox(height: 24),
                  const Divider(color: AppTheme.borderLight, height: 1),
                  const SizedBox(height: 20),

                  Row(
                    mainAxisAlignment: MainAxisAlignment.start,
                    children: [
                      InkWell(
                        onTap: () {
                          Navigator.pop(context, {
                            'mode': _selectedMode,
                            'typedNumber': widget.currentTypedNumber,
                            'prefix': _prefixController.text.trim(),
                            'nextNumber': _nextNumberController.text.trim(),
                            'restartFiscalYear': _restartFiscalYear,
                          });
                        },
                        borderRadius: BorderRadius.circular(4),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0xFF10B981), // Green
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Text(
                            'Save',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: Colors.white,
                              fontFamily: 'Inter',
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      InkWell(
                        onTap: () => Navigator.pop(context),
                        borderRadius: BorderRadius.circular(4),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 16,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            border: Border.all(color: const Color(0xFFD1D5DB)),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: const Text(
                            'Cancel',
                            style: TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.textPrimary,
                              fontFamily: 'Inter',
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
