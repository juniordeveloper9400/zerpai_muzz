// ignore_for_file: deprecated_member_use

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:zerpai_erp/core/logging/app_logger.dart';
import 'package:zerpai_erp/core/providers/entity_provider.dart';
import 'package:zerpai_erp/core/routing/app_routes.dart';
import 'package:zerpai_erp/core/theme/app_theme.dart';
import 'package:zerpai_erp/shared/widgets/inputs/dropdown_input.dart';
import 'package:zerpai_erp/shared/widgets/inputs/zerpai_date_picker.dart';
import 'package:zerpai_erp/shared/widgets/zerpai_layout.dart';

// ---------------------------------------------------------------------------
// Option models
// ---------------------------------------------------------------------------

class _ProductOption {
  const _ProductOption({required this.id, required this.name});
  final String id;
  final String name;
  @override
  String toString() => name;
}

class _VendorOption {
  const _VendorOption({required this.id, required this.name});
  final String id;
  final String name;
  @override
  String toString() => name;
}

class _CustomerOption {
  const _CustomerOption({required this.id, required this.name});
  final String id;
  final String name;
  @override
  String toString() => name;
}

// ---------------------------------------------------------------------------
// Row models
// ---------------------------------------------------------------------------

class _VendorMapping {
  _VendorMapping({
    this.existingId,
    String vendorProductName = '',
    String vendorProductCode = '',
    this.selectedVendor,
  })  : vendorProductNameCtrl = TextEditingController(text: vendorProductName),
        vendorProductCodeCtrl = TextEditingController(text: vendorProductCode);

  final String? existingId;
  final TextEditingController vendorProductNameCtrl;
  final TextEditingController vendorProductCodeCtrl;
  _VendorOption? selectedVendor;
  bool isActive = true;
  bool autoApply = false;

  void dispose() {
    vendorProductNameCtrl.dispose();
    vendorProductCodeCtrl.dispose();
  }
}

class _PurchaseOffer {
  _PurchaseOffer({String minQty = '', String offerQty = ''})
      : minQtyCtrl = TextEditingController(text: minQty),
        offerQtyCtrl = TextEditingController(text: offerQty);

  String? existingId;
  _VendorOption? selectedVendor;
  final TextEditingController minQtyCtrl;
  final TextEditingController offerQtyCtrl;
  DateTime? validFrom;
  DateTime? validTo;

  String get schemePreview {
    final min = minQtyCtrl.text.trim();
    final offer = offerQtyCtrl.text.trim();
    if (min.isEmpty || offer.isEmpty) return '—';
    return 'Buy $min Get $offer Free';
  }

  void dispose() {
    minQtyCtrl.dispose();
    offerQtyCtrl.dispose();
  }
}

class _SalesOffer {
  _SalesOffer({String minQty = '', String offerQty = ''})
      : minQtyCtrl = TextEditingController(text: minQty),
        offerQtyCtrl = TextEditingController(text: offerQty);

  String? existingId;
  _CustomerOption? selectedCustomer;
  final TextEditingController minQtyCtrl;
  final TextEditingController offerQtyCtrl;
  DateTime? validFrom;
  DateTime? validTo;

  String get schemePreview {
    final min = minQtyCtrl.text.trim();
    final offer = offerQtyCtrl.text.trim();
    if (min.isEmpty || offer.isEmpty) return '—';
    return 'Buy $min Get $offer Free';
  }

  void dispose() {
    minQtyCtrl.dispose();
    offerQtyCtrl.dispose();
  }
}

// ---------------------------------------------------------------------------
// Page
// ---------------------------------------------------------------------------

class ItemsItemTradeSetupCreatePage extends ConsumerStatefulWidget {
  const ItemsItemTradeSetupCreatePage({super.key, this.editProductId});

  /// When provided the product is pre-selected (edit mode).
  final String? editProductId;

  @override
  ConsumerState<ItemsItemTradeSetupCreatePage> createState() =>
      _ItemsItemTradeSetupCreatePageState();
}

class _ItemsItemTradeSetupCreatePageState
    extends ConsumerState<ItemsItemTradeSetupCreatePage> {
  int _tabIndex = 0;
  _ProductOption? _selectedProduct;

  final List<_VendorMapping> _vendorMappings = [];
  final List<_PurchaseOffer> _purchaseOffers = [];
  final List<_SalesOffer> _salesOffers = [];

  bool _isSaving = false;
  bool _isLoadingData = false;

  // Date anchor keys (per row — kept global for the whole tab to avoid key conflicts)
  final _dateKeys = <String, GlobalKey>{};

  @override
  void initState() {
    super.initState();
    if (widget.editProductId != null) {
      _loadProductById(widget.editProductId!);
    } else {
      // Start with one empty row so inputs are immediately visible
      _vendorMappings.add(_VendorMapping());
      _purchaseOffers.add(_PurchaseOffer());
      _salesOffers.add(_SalesOffer());
    }
  }

  @override
  void dispose() {
    for (final m in _vendorMappings) {
      m.dispose();
    }
    for (final o in _purchaseOffers) {
      o.dispose();
    }
    for (final o in _salesOffers) {
      o.dispose();
    }
    super.dispose();
  }

  // ---- Data loading ----

  Future<void> _loadProductById(String productId) async {
    setState(() => _isLoadingData = true);
    try {
      final m = await Supabase.instance.client
          .from('products')
          .select('id, product_name')
          .eq('id', productId)
          .single();
      final product = _ProductOption(
        id: m['id'] as String,
        name: m['product_name'] as String? ?? '',
      );
      if (mounted) {
        setState(() => _selectedProduct = product);
        await _loadDataForProduct(product.id);
      }
    } catch (e) {
      AppLogger.error('Failed to load product', error: e, module: 'ItemTradeSetup');
      if (mounted) setState(() => _isLoadingData = false);
    }
  }

  Future<void> _loadDataForProduct(String productId) async {
    setState(() => _isLoadingData = true);
    try {
      // Load vendor mappings from product_vendor_mappings
      final mappingRes = await Supabase.instance.client
          .from('product_vendor_mappings')
          .select('id, mapping_name, vendor_product_code, vendor_id, vendors(id, display_name)')
          .eq('item_id', productId);

      for (final m in _vendorMappings) {
        m.dispose();
      }
      _vendorMappings.clear();

      for (final row in (mappingRes as List<dynamic>)) {
        final r = row as Map<String, dynamic>;
        final vendorMap = r['vendors'] as Map<String, dynamic>?;
        _vendorMappings.add(_VendorMapping(
          existingId: r['id'] as String?,
          vendorProductName: r['mapping_name'] as String? ?? '',
          vendorProductCode: r['vendor_product_code'] as String? ?? '',
          selectedVendor: vendorMap != null
              ? _VendorOption(
                  id: vendorMap['id'] as String,
                  name: vendorMap['display_name'] as String? ?? '',
                )
              : null,
        ));
      }

      // Purchase & Sales offers: TODO — wire up when item_purchase_offers and
      // item_sales_offers tables are created in the DB schema.

      if (mounted) setState(() => _isLoadingData = false);
    } catch (e) {
      AppLogger.error('Failed to load trade setup data', error: e, module: 'ItemTradeSetup');
      if (mounted) setState(() => _isLoadingData = false);
    }
  }

  // ---- Product search ----

  Future<List<_ProductOption>> _searchProducts(String query) async {
    try {
      final res = await Supabase.instance.client
          .from('products')
          .select('id, product_name')
          .ilike('product_name', '%$query%')
          .limit(40);
      return (res as List<dynamic>).map((r) {
        final m = r as Map<String, dynamic>;
        return _ProductOption(
          id: m['id'] as String,
          name: m['product_name'] as String? ?? '',
        );
      }).toList();
    } catch (_) {
      return [];
    }
  }

  // ---- Vendor search ----

  Future<List<_VendorOption>> _searchVendors(String query) async {
    try {
      final entityId = ref.read(entityProvider).entityId;
      var q = Supabase.instance.client
          .from('vendors')
          .select('id, display_name');
      if (entityId != null) q = q.eq('entity_id', entityId);
      final res = await q.ilike('display_name', '%$query%').limit(40);
      return (res as List<dynamic>).map((r) {
        final m = r as Map<String, dynamic>;
        return _VendorOption(
          id: m['id'] as String,
          name: m['display_name'] as String? ?? '',
        );
      }).toList();
    } catch (_) {
      return [];
    }
  }

  // ---- Customer search ----

  Future<List<_CustomerOption>> _searchCustomers(String query) async {
    try {
      final entityId = ref.read(entityProvider).entityId;
      var q = Supabase.instance.client
          .from('customers')
          .select('id, display_name');
      if (entityId != null) q = q.eq('entity_id', entityId);
      final res = await q.ilike('display_name', '%$query%').limit(40);
      return (res as List<dynamic>).map((r) {
        final m = r as Map<String, dynamic>;
        return _CustomerOption(
          id: m['id'] as String,
          name: m['display_name'] as String? ?? '',
        );
      }).toList();
    } catch (_) {
      return [];
    }
  }

  // ---- Save ----

  Future<void> _save() async {
    if (_selectedProduct == null) {
      _showError('Please select a product first.');
      return;
    }
    setState(() => _isSaving = true);
    try {
      final productId = _selectedProduct!.id;

      // Tab 1: persist vendor mappings
      await Supabase.instance.client
          .from('product_vendor_mappings')
          .delete()
          .eq('item_id', productId);

      final toInsert = _vendorMappings
          .where((m) => m.vendorProductNameCtrl.text.trim().isNotEmpty)
          .map((m) => {
                'item_id': productId,
                'vendor_id': m.selectedVendor?.id,
                'mapping_name': m.vendorProductNameCtrl.text.trim(),
                'vendor_product_code':
                    m.vendorProductCodeCtrl.text.trim().isEmpty
                        ? null
                        : m.vendorProductCodeCtrl.text.trim(),
              })
          .toList();

      if (toInsert.isNotEmpty) {
        await Supabase.instance.client
            .from('product_vendor_mappings')
            .insert(toInsert);
      }

      // Tab 2 & 3: persist purchase/sales offers when tables are ready.

      if (mounted) context.go(AppRoutes.itemTradeSetup);
    } catch (e) {
      AppLogger.error('Failed to save trade setup', error: e, module: 'ItemTradeSetup');
      if (mounted) _showError('Failed to save. Please try again.');
    } finally {
      if (mounted) setState(() => _isSaving = false);
    }
  }

  void _showError(String msg) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: AppTheme.errorRed,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  // ---- Row helpers ----

  void _addVendorMapping() {
    setState(() => _vendorMappings.add(_VendorMapping()));
  }

  void _removeVendorMapping(int index) {
    final m = _vendorMappings.removeAt(index);
    m.dispose();
    setState(() {});
  }

  void _addPurchaseOffer() {
    setState(() => _purchaseOffers.add(_PurchaseOffer()));
  }

  void _removePurchaseOffer(int index) {
    final o = _purchaseOffers.removeAt(index);
    o.dispose();
    setState(() {});
  }

  void _addSalesOffer() {
    setState(() => _salesOffers.add(_SalesOffer()));
  }

  void _removeSalesOffer(int index) {
    final o = _salesOffers.removeAt(index);
    o.dispose();
    setState(() {});
  }

  GlobalKey _dateKey(String tag) =>
      _dateKeys.putIfAbsent(tag, () => GlobalKey());

  // ---- Build ----

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        SingleActivator(LogicalKeyboardKey.keyS, control: true): () {
          if (!_isSaving) _save();
        },
        const SingleActivator(LogicalKeyboardKey.escape): () {
          if (_isSaving) return;
          if (context.canPop()) {
            context.pop();
          } else {
            context.go(AppRoutes.itemTradeSetup);
          }
        },
      },
      child: Focus(
        autofocus: true,
        child: ZerpaiLayout(
          pageTitle: '',
          enableBodyScroll: false,
          useHorizontalPadding: false,
          useTopPadding: false,
          child: _isLoadingData
              ? const Center(child: CircularProgressIndicator())
              : Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildItemSearchSection(),
                    _buildTabBar(),
                    Expanded(child: _buildTabContent()),
                    _buildFooter(),
                  ],
                ),
        ),
      ),
    );
  }

  // ---- Item search section ----

  Widget _buildItemSearchSection() {
    final isEdit = widget.editProductId != null;
    return Container(
      color: Colors.white,
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            isEdit ? 'Edit Trade Setup' : 'New Trade Setup',
            style: const TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w700,
              color: AppTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 16),
          const Text(
            'Item Name',
            style: TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w500,
              color: AppTheme.textSecondary,
            ),
          ),
          const SizedBox(height: 6),
          SizedBox(
            width: 520,
            child: FormDropdown<_ProductOption>(
              value: _selectedProduct,
              items: _selectedProduct != null ? [_selectedProduct!] : [],
              hint: 'Search item…',
              displayStringForValue: (p) => p.name,
              searchStringForValue: (p) => p.name,
              onSearch: _searchProducts,
              showSearch: true,
              enabled: widget.editProductId == null,
              onChanged: (v) async {
                setState(() => _selectedProduct = v);
                if (v != null) await _loadDataForProduct(v.id);
              },
            ),
          ),
        ],
      ),
    );
  }

  // ---- Tab bar ----

  Widget _buildTabBar() {
    const tabs = ['Item Mapping', 'Purchase Offer', 'Sales Offer'];
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          top: BorderSide(color: AppTheme.borderColor),
          bottom: BorderSide(color: AppTheme.borderColor),
        ),
      ),
      child: Row(
        children: List.generate(tabs.length, (i) {
          final selected = _tabIndex == i;
          return GestureDetector(
            onTap: () => setState(() => _tabIndex = i),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
              decoration: BoxDecoration(
                border: Border(
                  bottom: BorderSide(
                    color: selected
                        ? AppTheme.successGreen
                        : Colors.transparent,
                    width: 2.5,
                  ),
                ),
              ),
              child: Text(
                tabs[i],
                style: TextStyle(
                  fontSize: 13,
                  fontWeight:
                      selected ? FontWeight.w600 : FontWeight.w400,
                  color: selected
                      ? AppTheme.successGreen
                      : AppTheme.textSecondary,
                ),
              ),
            ),
          );
        }),
      ),
    );
  }

  // ---- Tab content dispatcher ----

  Widget _buildTabContent() {
    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: switch (_tabIndex) {
        0 => _buildItemMappingTab(),
        1 => _buildPurchaseOfferTab(),
        2 => _buildSalesOfferTab(),
        _ => const SizedBox.shrink(),
      },
    );
  }

  // ---- Tab 1 — Item Mapping ----

  Widget _buildItemMappingTab() {
    return _SectionCard(
      title: 'Vendor Information',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Always-visible column header row — height matches input field height
          Container(
            height: 40,
            decoration: const BoxDecoration(
              color: AppTheme.bgLight,
              border: Border(
                top: BorderSide(color: AppTheme.borderColor),
                bottom: BorderSide(color: AppTheme.borderColor),
              ),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 0),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: const [
                Expanded(
                  child: Text('Vendor Product Name', style: _colHeaderStyle),
                ),
                SizedBox(width: 12),
                Expanded(
                  child: Text('Vendor Product Code', style: _colHeaderStyle),
                ),
                SizedBox(width: 12),
                Expanded(
                  child: Text('Vendor Name', style: _colHeaderStyle),
                ),
                SizedBox(width: 96),
              ],
            ),
          ),

          // Data rows or empty state
          if (_vendorMappings.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Text(
                'No vendor mappings yet. Click "Add Another Vendor" to add one.',
                style: TextStyle(fontSize: 13, color: AppTheme.textMuted),
              ),
            )
          else
            ...List.generate(_vendorMappings.length, (i) {
              final m = _vendorMappings[i];
              return Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      flex: 3,
                      child: _rowTextField(
                          m.vendorProductNameCtrl, 'e.g. SP-250-GOLD'),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 3,
                      child: _rowTextField(
                          m.vendorProductCodeCtrl, 'e.g. V-99821'),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      flex: 3,
                      child: FormDropdown<_VendorOption>(
                        value: m.selectedVendor,
                        items: m.selectedVendor != null
                            ? [m.selectedVendor!]
                            : [],
                        hint: 'Select vendor…',
                        displayStringForValue: (v) => v.name,
                        searchStringForValue: (v) => v.name,
                        onSearch: _searchVendors,
                        showSearch: true,
                        onChanged: (v) => setState(
                            () => _vendorMappings[i].selectedVendor = v),
                      ),
                    ),
                    const SizedBox(width: 4),
                    _VendorRowMenu(
                      isActive: m.isActive,
                      autoApply: m.autoApply,
                      onToggleActive: () => setState(
                          () => _vendorMappings[i].isActive =
                              !_vendorMappings[i].isActive),
                      onToggleAutoApply: () => setState(
                          () => _vendorMappings[i].autoApply =
                              !_vendorMappings[i].autoApply),
                      onDelete: () => _removeVendorMapping(i),
                    ),
                    IconButton(
                      icon: const Icon(LucideIcons.x,
                          size: 16, color: AppTheme.textMuted),
                      tooltip: 'Remove',
                      onPressed: () => _removeVendorMapping(i),
                    ),
                  ],
                ),
              );
            }),

          const SizedBox(height: 14),
          _AddRowButton(
            label: 'Add Another Vendor',
            onTap: _addVendorMapping,
          ),
        ],
      ),
    );
  }

  // ---- Tab 2 — Purchase Offer ----

  Widget _buildPurchaseOfferTab() {
    return _SectionCard(
      title: 'Purchase Offer Information',
      trailing: OutlinedButton.icon(
        onPressed: () {},
        icon: const Icon(LucideIcons.history, size: 14),
        label: const Text('Purchase History'),
        style: OutlinedButton.styleFrom(
          foregroundColor: AppTheme.textSecondary,
          side: const BorderSide(color: AppTheme.borderColor),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
          textStyle:
              const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(6)),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Always-visible column header row
          _offerColHeader(isVendor: true),

          // Rows or empty state
          if (_purchaseOffers.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Text('No purchase offers yet. Click "Add New Offer" to add one.',
                  style: TextStyle(fontSize: 13, color: AppTheme.textMuted)),
            )
          else
            ...List.generate(_purchaseOffers.length, (i) {
              final o = _purchaseOffers[i];
              return Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      flex: 3,
                      child: FormDropdown<_VendorOption>(
                        value: o.selectedVendor,
                        items: o.selectedVendor != null
                            ? [o.selectedVendor!]
                            : [],
                        hint: 'Select vendor…',
                        displayStringForValue: (v) => v.name,
                        searchStringForValue: (v) => v.name,
                        onSearch: _searchVendors,
                        showSearch: true,
                        onChanged: (v) =>
                            setState(() => _purchaseOffers[i].selectedVendor = v),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 80,
                      child: _numField(o.minQtyCtrl, '0',
                          onChanged: () => setState(() {})),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 80,
                      child: _numField(o.offerQtyCtrl, '0',
                          onChanged: () => setState(() {})),
                    ),
                    const SizedBox(width: 10),
                    Expanded(flex: 3, child: _SchemeBadge(o.schemePreview)),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 110,
                      child: _DateCell(
                        anchorKey: _dateKey('po_from_$i'),
                        date: o.validFrom,
                        placeholder: 'From date',
                        onPick: (d) =>
                            setState(() => _purchaseOffers[i].validFrom = d),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 110,
                      child: _DateCell(
                        anchorKey: _dateKey('po_to_$i'),
                        date: o.validTo,
                        placeholder: 'To date',
                        onPick: (d) =>
                            setState(() => _purchaseOffers[i].validTo = d),
                      ),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      icon: const Icon(LucideIcons.moreVertical,
                          size: 16, color: AppTheme.textMuted),
                      onPressed: () {},
                    ),
                    IconButton(
                      icon: const Icon(LucideIcons.trash2,
                          size: 15, color: AppTheme.textMuted),
                      onPressed: () => _removePurchaseOffer(i),
                    ),
                  ],
                ),
              );
            }),

          const SizedBox(height: 14),
          _AddRowButton(label: 'Add New Offer', onTap: _addPurchaseOffer),
        ],
      ),
    );
  }

  // ---- Tab 3 — Sales Offer ----

  Widget _buildSalesOfferTab() {
    return _SectionCard(
      title: 'Sales Offer Information',
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Always-visible column header row
          _offerColHeader(isVendor: false),

          // Rows or empty state
          if (_salesOffers.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 16),
              child: Text('No sales offers yet. Click "Add New Offer" to add one.',
                  style: TextStyle(fontSize: 13, color: AppTheme.textMuted)),
            )
          else
            ...List.generate(_salesOffers.length, (i) {
              final o = _salesOffers[i];
              return Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      flex: 3,
                      child: FormDropdown<_CustomerOption>(
                        value: o.selectedCustomer,
                        items: o.selectedCustomer != null
                            ? [o.selectedCustomer!]
                            : [],
                        hint: 'Select customer…',
                        displayStringForValue: (c) => c.name,
                        searchStringForValue: (c) => c.name,
                        onSearch: _searchCustomers,
                        showSearch: true,
                        onChanged: (c) =>
                            setState(() => _salesOffers[i].selectedCustomer = c),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 80,
                      child: _numField(o.minQtyCtrl, '0',
                          onChanged: () => setState(() {})),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 80,
                      child: _numField(o.offerQtyCtrl, '0',
                          onChanged: () => setState(() {})),
                    ),
                    const SizedBox(width: 10),
                    Expanded(flex: 3, child: _SchemeBadge(o.schemePreview),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 110,
                      child: _DateCell(
                        anchorKey: _dateKey('so_from_$i'),
                        date: o.validFrom,
                        placeholder: 'From date',
                        onPick: (d) =>
                            setState(() => _salesOffers[i].validFrom = d),
                      ),
                    ),
                    const SizedBox(width: 10),
                    SizedBox(
                      width: 110,
                      child: _DateCell(
                        anchorKey: _dateKey('so_to_$i'),
                        date: o.validTo,
                        placeholder: 'To date',
                        onPick: (d) =>
                            setState(() => _salesOffers[i].validTo = d),
                      ),
                    ),
                    const SizedBox(width: 4),
                    IconButton(
                      icon: const Icon(LucideIcons.moreVertical,
                          size: 16, color: AppTheme.textMuted),
                      tooltip: 'Options',
                      onPressed: () {},
                    ),
                    IconButton(
                      icon: const Icon(LucideIcons.x,
                          size: 15, color: AppTheme.textMuted),
                      tooltip: 'Remove',
                      onPressed: () => _removeSalesOffer(i),
                    ),
                  ],
                ),
              );
            }),

          const SizedBox(height: 14),
          _AddRowButton(label: 'Add New Offer', onTap: _addSalesOffer),
        ],
      ),
    );
  }

  // ---- Offer column header (shared by Purchase + Sales Offer tabs) ----

  Widget _offerColHeader({required bool isVendor}) {
    return Container(
      height: 40,
      decoration: const BoxDecoration(
        color: AppTheme.bgLight,
        border: Border(
          top: BorderSide(color: AppTheme.borderColor),
          bottom: BorderSide(color: AppTheme.borderColor),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Expanded(
            flex: 3,
            child: Text(
              isVendor ? 'Vendor Name' : 'Customer Name',
              style: _colHeaderStyle,
            ),
          ),
          const SizedBox(width: 10),
          const SizedBox(
            width: 80,
            child: Text('Min Qty', style: _colHeaderStyle),
          ),
          const SizedBox(width: 10),
          const SizedBox(
            width: 80,
            child: Text('Offer Qty', style: _colHeaderStyle),
          ),
          const SizedBox(width: 10),
          const Expanded(
            flex: 3,
            child: Text('Scheme Preview', style: _colHeaderStyle),
          ),
          const SizedBox(width: 10),
          const SizedBox(
            width: 110,
            child: Text('Valid From', style: _colHeaderStyle),
          ),
          const SizedBox(width: 10),
          const SizedBox(
            width: 110,
            child: Text('Valid To', style: _colHeaderStyle),
          ),
          const SizedBox(width: 96),
        ],
      ),
    );
  }

  // ---- Footer ----

  Widget _buildFooter() {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(top: BorderSide(color: AppTheme.borderColor)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 14),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          OutlinedButton(
            onPressed: _isSaving
                ? null
                : () => context.canPop()
                    ? context.pop()
                    : context.go(AppRoutes.itemTradeSetup),
            style: OutlinedButton.styleFrom(
              foregroundColor: AppTheme.textBody,
              side: const BorderSide(color: AppTheme.borderColor),
              padding:
                  const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              textStyle: const TextStyle(
                  fontSize: 14, fontWeight: FontWeight.w500),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6)),
            ),
            child: const Text('Cancel'),
          ),
          const SizedBox(width: 10),
          ElevatedButton(
            onPressed: _isSaving ? null : _save,
            style: ElevatedButton.styleFrom(
              backgroundColor: AppTheme.successGreen,
              foregroundColor: Colors.white,
              disabledBackgroundColor:
                  AppTheme.successGreen.withOpacity(0.6),
              padding:
                  const EdgeInsets.symmetric(horizontal: 20, vertical: 10),
              elevation: 0,
              textStyle: const TextStyle(
                  fontSize: 14, fontWeight: FontWeight.w600),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(6)),
            ),
            child: _isSaving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(
                        strokeWidth: 2, color: Colors.white),
                  )
                : const Text('Save Changes'),
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Small helper widgets
// ---------------------------------------------------------------------------

const _colHeaderStyle = TextStyle(
  fontSize: 11,
  fontWeight: FontWeight.w600,
  color: AppTheme.textMuted,
  letterSpacing: 0.4,
);

Widget _rowTextField(TextEditingController ctrl, String hint) =>
    TextFormField(
      controller: ctrl,
      style: const TextStyle(fontSize: 13, color: AppTheme.textPrimary),
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(fontSize: 13, color: AppTheme.textMuted),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
        isDense: true,
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(4),
          borderSide: const BorderSide(color: AppTheme.borderColor),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(4),
          borderSide: const BorderSide(color: AppTheme.borderColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(4),
          borderSide:
              const BorderSide(color: AppTheme.primaryBlue, width: 1.5),
        ),
      ),
    );

Widget _numField(TextEditingController ctrl, String hint,
        {VoidCallback? onChanged}) =>
    TextFormField(
      controller: ctrl,
      onChanged: onChanged != null ? (_) => onChanged() : null,
      keyboardType: const TextInputType.numberWithOptions(decimal: false),
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      style: const TextStyle(fontSize: 13, color: AppTheme.textPrimary),
      textAlign: TextAlign.right,
      decoration: InputDecoration(
        hintText: hint,
        hintStyle: const TextStyle(fontSize: 13, color: AppTheme.textMuted),
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 10, vertical: 13),
        isDense: true,
        filled: true,
        fillColor: Colors.white,
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(4),
          borderSide: const BorderSide(color: AppTheme.borderColor),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(4),
          borderSide: const BorderSide(color: AppTheme.borderColor),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(4),
          borderSide:
              const BorderSide(color: AppTheme.primaryBlue, width: 1.5),
        ),
      ),
    );

// ---------------------------------------------------------------------------
// Vendor row ⋮ menu
// ---------------------------------------------------------------------------

class _VendorRowMenu extends StatefulWidget {
  const _VendorRowMenu({
    required this.isActive,
    required this.autoApply,
    required this.onToggleActive,
    required this.onToggleAutoApply,
    required this.onDelete,
  });

  final bool isActive;
  final bool autoApply;
  final VoidCallback onToggleActive;
  final VoidCallback onToggleAutoApply;
  final VoidCallback onDelete;

  @override
  State<_VendorRowMenu> createState() => _VendorRowMenuState();
}

class _VendorRowMenuState extends State<_VendorRowMenu> {
  final _controller = MenuController();

  @override
  Widget build(BuildContext context) {
    return MenuAnchor(
      controller: _controller,
      style: MenuStyle(
        backgroundColor: WidgetStateProperty.all(Colors.white),
        elevation: WidgetStateProperty.all(4),
        shape: WidgetStateProperty.all(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
        ),
        padding: WidgetStateProperty.all(
            const EdgeInsets.symmetric(vertical: 4)),
      ),
      menuChildren: [
        // Active / Inactive
        MenuItemButton(
          onPressed: () {
            _controller.close();
            widget.onToggleActive();
          },
          leadingIcon: Icon(
            widget.isActive
                ? LucideIcons.toggleRight
                : LucideIcons.toggleLeft,
            size: 16,
            color: widget.isActive
                ? AppTheme.successGreen
                : AppTheme.textMuted,
          ),
          child: Text(
            widget.isActive ? 'Active' : 'Inactive',
            style: const TextStyle(
                fontSize: 13, color: AppTheme.textPrimary),
          ),
        ),
        // Enable Auto-Apply
        MenuItemButton(
          onPressed: () {
            _controller.close();
            widget.onToggleAutoApply();
          },
          leadingIcon: Icon(
            LucideIcons.zap,
            size: 16,
            color: widget.autoApply
                ? AppTheme.primaryBlue
                : AppTheme.textMuted,
          ),
          child: Text(
            widget.autoApply ? 'Auto-Apply On' : 'Enable Auto-Apply',
            style: const TextStyle(
                fontSize: 13, color: AppTheme.textPrimary),
          ),
        ),
        const Divider(height: 1, thickness: 1, color: AppTheme.borderColor),
        // Delete
        MenuItemButton(
          onPressed: () {
            _controller.close();
            widget.onDelete();
          },
          leadingIcon: const Icon(LucideIcons.trash2,
              size: 16, color: AppTheme.errorRed),
          child: const Text(
            'Delete',
            style: TextStyle(fontSize: 13, color: AppTheme.errorRed),
          ),
        ),
      ],
      child: IconButton(
        icon: const Icon(LucideIcons.moreVertical,
            size: 16, color: AppTheme.textMuted),
        tooltip: 'Options',
        onPressed: () => _controller.open(),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Scheme badge
// ---------------------------------------------------------------------------

class _SchemeBadge extends StatelessWidget {
  const _SchemeBadge(this.label);
  final String label;

  @override
  Widget build(BuildContext context) {
    if (label == '—') {
      return const Text('—',
          style: TextStyle(fontSize: 13, color: AppTheme.textMuted));
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: AppTheme.successGreen.withOpacity(0.1),
        borderRadius: BorderRadius.circular(4),
        border: Border.all(
            color: AppTheme.successGreen.withOpacity(0.3)),
      ),
      child: Text(
        label,
        style: const TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w500,
          color: AppTheme.successGreen,
        ),
        overflow: TextOverflow.ellipsis,
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Date cell
// ---------------------------------------------------------------------------

class _DateCell extends StatelessWidget {
  const _DateCell({
    required this.anchorKey,
    required this.date,
    required this.onPick,
    this.placeholder,
  });

  final GlobalKey anchorKey;
  final DateTime? date;
  final ValueChanged<DateTime> onPick;
  final String? placeholder;

  @override
  Widget build(BuildContext context) {
    final label = date != null
        ? '${date!.year.toString().padLeft(4, '0')}-${date!.month.toString().padLeft(2, '0')}-${date!.day.toString().padLeft(2, '0')}'
        : (placeholder ?? 'Pick date');

    return GestureDetector(
      onTap: () async {
        final picked = await ZerpaiDatePicker.show(
          context,
          initialDate: date ?? DateTime.now(),
          targetKey: anchorKey,
        );
        if (picked != null) onPick(picked);
      },
      child: Container(
        key: anchorKey,
        height: 36,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: Colors.white,
          border: Border.all(color: AppTheme.borderColor),
          borderRadius: BorderRadius.circular(4),
        ),
        child: Row(
          children: [
            const Icon(LucideIcons.calendar,
                size: 13, color: AppTheme.textMuted),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 12,
                  color: date != null
                      ? AppTheme.textPrimary
                      : AppTheme.textMuted,
                ),
                overflow: TextOverflow.ellipsis,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Section card
// ---------------------------------------------------------------------------

class _SectionCard extends StatelessWidget {
  const _SectionCard({
    required this.title,
    required this.child,
    this.trailing,
  });

  final String title;
  final Widget child;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: AppTheme.borderColor),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
            child: Row(
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    fontSize: 14,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.textPrimary,
                  ),
                ),
                if (trailing != null) ...[
                  const Spacer(),
                  trailing!,
                ],
              ],
            ),
          ),
          const Divider(height: 1, color: AppTheme.borderColor),
          Padding(
            padding: const EdgeInsets.all(16),
            child: child,
          ),
        ],
      ),
    );
  }
}

// ---------------------------------------------------------------------------
// Add row button
// ---------------------------------------------------------------------------

class _AddRowButton extends StatelessWidget {
  const _AddRowButton({required this.label, required this.onTap});

  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Icon(LucideIcons.plusCircle,
              size: 15, color: AppTheme.successGreen),
          const SizedBox(width: 6),
          Text(
            label,
            style: const TextStyle(
              fontSize: 13,
              color: AppTheme.successGreen,
              fontWeight: FontWeight.w500,
            ),
          ),
        ],
      ),
    );
  }
}
