// FILE: lib/modules/sales/customers/presentation/widgets/customer_address_panel.dart
//
// Billing/shipping address block for customer-bound sales documents
// (delivery challans, sales orders, invoices, credit notes).
//
// Pencil on a column header -> anchored list of the customer's addresses.
// Picking one makes it the document's billing/shipping address; the pencil on a
// card opens the shared [AddressDialog] to edit it. Both paths persist to the
// customer record via `salesOrderControllerProvider.updateCustomer`, which also
// invalidates `salesCustomersProvider` so pickers refresh.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:zerpai_erp/core/theme/app_theme.dart';
import 'package:zerpai_erp/modules/sales/customers/data/models/sales_customer_model.dart';
import 'package:zerpai_erp/modules/sales/sales_orders/controllers/sales_order_controller.dart';
import 'package:zerpai_erp/shared/services/lookup_service.dart';
import 'package:zerpai_erp/shared/utils/zerpai_toast.dart';
import 'package:zerpai_erp/shared/widgets/dialogs/address_dialog.dart';

class CustomerAddressPanel extends ConsumerStatefulWidget {
  const CustomerAddressPanel({
    super.key,
    required this.customer,
    required this.onCustomerChanged,
    this.columnGap = 56,
  });

  /// The customer whose addresses are shown. The panel edits the customer
  /// record itself — there is no per-document address override.
  final SalesCustomer customer;

  /// Fired with the updated customer after an address is picked or edited, so
  /// the host page can refresh dependent state (place of supply, taxes).
  final ValueChanged<SalesCustomer> onCustomerChanged;

  final double columnGap;

  @override
  ConsumerState<CustomerAddressPanel> createState() =>
      _CustomerAddressPanelState();
}

class _CustomerAddressPanelState extends ConsumerState<CustomerAddressPanel> {
  OverlayEntry? _addressDropdownOverlay;
  final LayerLink _billingLink = LayerLink();
  final LayerLink _shippingLink = LayerLink();

  @override
  void dispose() {
    _closeAddressDropdownOverlay();
    super.dispose();
  }

  SalesCustomer get _customer => widget.customer;

  // ---------------------------------------------------------------------------
  // Address plumbing
  // ---------------------------------------------------------------------------

  Map<String, dynamic> _normalizeAddress(Map<String, dynamic> address) {
    return {
      'attention': address['attention']?.toString() ?? '',
      'street1': (address['street1'] ?? address['street'] ?? '').toString(),
      'street2': (address['street2'] ?? address['place'] ?? '').toString(),
      'city': address['city']?.toString() ?? '',
      'state': address['state']?.toString() ?? '',
      'zip': (address['zip'] ?? address['pincode'] ?? '').toString(),
      'country':
          (address['country'] ?? address['countryRegion'] ?? '').toString(),
      'phone': address['phone']?.toString() ?? '',
      if (address['id'] != null) 'id': address['id'].toString(),
    };
  }

  bool _areAddressesEqual(Map<String, dynamic> a, Map<String, dynamic> b) {
    String norm(dynamic val) => (val?.toString() ?? '').trim().toLowerCase();
    final na = _normalizeAddress(a);
    final nb = _normalizeAddress(b);
    for (final key in const [
      'street1',
      'street2',
      'city',
      'state',
      'zip',
      'country',
      'phone',
      'attention',
    ]) {
      if (norm(na[key]) != norm(nb[key])) return false;
    }
    return true;
  }

  bool _hasBillingAddress(SalesCustomer c) => [
        c.billingAddressStreet1,
        c.billingAddressStreet2,
        c.billingAddressCity,
        c.billingAddressZip,
        c.billingAddressCountryId,
        c.billingAddressStateId,
      ].any((v) => v != null && v.toString().isNotEmpty);

  bool _hasShippingAddress(SalesCustomer c) => [
        c.shippingAddressStreet1,
        c.shippingAddressStreet2,
        c.shippingAddressCity,
        c.shippingAddressZip,
        c.shippingAddressCountryId,
        c.shippingAddressStateId,
      ].any((v) => v != null && v.toString().isNotEmpty);

  /// The customer's saved addresses, as the list shown under the pencil.
  List<Map<String, dynamic>> _getAllCustomerAddresses(SalesCustomer c) {
    final attention = c.companyName ?? c.displayName;
    return [
      if (_hasBillingAddress(c))
        {
          'attention': attention,
          'street1': c.billingAddressStreet1 ?? '',
          'street2': c.billingAddressStreet2 ?? '',
          'city': c.billingAddressCity ?? '',
          'state': c.billingAddressStateId ?? '',
          'zip': c.billingAddressZip ?? '',
          'country': c.billingAddressCountryId ?? '',
          'phone': c.billingAddressPhone ?? '',
          'is_default_billing': true,
          'address_type': 'billing',
        },
      if (_hasShippingAddress(c))
        {
          'attention': attention,
          'street1': c.shippingAddressStreet1 ?? '',
          'street2': c.shippingAddressStreet2 ?? '',
          'city': c.shippingAddressCity ?? '',
          'state': c.shippingAddressStateId ?? '',
          'zip': c.shippingAddressZip ?? '',
          'country': c.shippingAddressCountryId ?? '',
          'phone': c.shippingAddressPhone ?? '',
          'is_default_shipping': true,
          'address_type': 'shipping',
        },
    ];
  }

  /// Country/state are stored as UUIDs but may arrive as names or codes; the
  /// API only accepts UUIDs, so resolve against the lookup providers.
  String? _resolveCountryUuid(String? country) {
    if (country == null || country.isEmpty) return country;
    final countries = ref.read(countriesProvider(null)).valueOrNull ?? [];
    final match = countries.firstWhere(
      (item) =>
          item['id'] == country ||
          item['name']?.toLowerCase() == country.toLowerCase() ||
          item['shortCode']?.toLowerCase() == country.toLowerCase(),
      orElse: () => <String, String>{},
    );
    return match['id'] ?? country;
  }

  String? _resolveStateUuid(String? state, String? countryUuid) {
    if (state == null || state.isEmpty) return state;
    if (countryUuid == null || countryUuid.isEmpty) return state;
    final states = ref.read(statesProvider(countryUuid)).valueOrNull ?? [];
    final match = states.firstWhere(
      (item) =>
          item['id'] == state ||
          item['name']?.toLowerCase() == state.toLowerCase() ||
          item['code']?.toLowerCase() == state.toLowerCase(),
      orElse: () => <String, String>{},
    );
    return match['id'] ?? state;
  }

  /// Builds the full billing+shipping payload, replacing only the side being
  /// edited and passing the other side through untouched.
  Map<String, dynamic> _buildCustomerPayload({
    required Map<String, dynamic> addr,
    required bool isBilling,
  }) {
    final c = _customer;

    final billingCountry =
        isBilling ? addr['country'] as String? : c.billingAddressCountryId;
    final shippingCountry =
        !isBilling ? addr['country'] as String? : c.shippingAddressCountryId;
    final billingCountryUuid = _resolveCountryUuid(billingCountry);
    final shippingCountryUuid = _resolveCountryUuid(shippingCountry);

    final billingState =
        isBilling ? addr['state'] as String? : c.billingAddressStateId;
    final shippingState =
        !isBilling ? addr['state'] as String? : c.shippingAddressStateId;

    return {
      'billingAddress': {
        'street1': isBilling ? addr['street1'] : c.billingAddressStreet1,
        'place': isBilling ? addr['street2'] : c.billingAddressStreet2,
        'city': isBilling ? addr['city'] : c.billingAddressCity,
        'stateId': _resolveStateUuid(billingState, billingCountryUuid),
        'zip': isBilling ? addr['zip'] : c.billingAddressZip,
        'countryId': billingCountryUuid,
        'phone': isBilling ? addr['phone'] : c.billingAddressPhone,
      },
      'shippingAddress': {
        'street1': !isBilling ? addr['street1'] : c.shippingAddressStreet1,
        'place': !isBilling ? addr['street2'] : c.shippingAddressStreet2,
        'city': !isBilling ? addr['city'] : c.shippingAddressCity,
        'stateId': _resolveStateUuid(shippingState, shippingCountryUuid),
        'zip': !isBilling ? addr['zip'] : c.shippingAddressZip,
        'countryId': shippingCountryUuid,
        'phone': !isBilling ? addr['phone'] : c.shippingAddressPhone,
      },
    };
  }

  SalesCustomer _applyLocally({
    required Map<String, dynamic> addr,
    required bool isBilling,
    String? stateLabel,
    String? countryLabel,
  }) {
    final state = stateLabel ?? addr['state'] as String?;
    final country = countryLabel ?? addr['country'] as String?;
    if (isBilling) {
      return _customer.copyWith(
        billingAddressStreet1: addr['street1'] as String?,
        billingAddressStreet2: addr['street2'] as String?,
        billingAddressCity: addr['city'] as String?,
        billingAddressStateId: state,
        billingAddressZip: addr['zip'] as String?,
        billingAddressCountryId: country,
        billingAddressPhone: addr['phone'] as String?,
      );
    }
    return _customer.copyWith(
      shippingAddressStreet1: addr['street1'] as String?,
      shippingAddressStreet2: addr['street2'] as String?,
      shippingAddressCity: addr['city'] as String?,
      shippingAddressStateId: state,
      shippingAddressZip: addr['zip'] as String?,
      shippingAddressCountryId: country,
      shippingAddressPhone: addr['phone'] as String?,
    );
  }

  Future<void> _saveAddress({
    required Map<String, dynamic> addr,
    required bool isBilling,
    String? stateLabel,
    String? countryLabel,
  }) async {
    final payload = _buildCustomerPayload(addr: addr, isBilling: isBilling);

    widget.onCustomerChanged(
      _applyLocally(
        addr: addr,
        isBilling: isBilling,
        stateLabel: stateLabel,
        countryLabel: countryLabel,
      ),
    );

    try {
      await ref
          .read(salesOrderControllerProvider.notifier)
          .updateCustomer(_customer.id, payload);
      if (mounted) {
        ZerpaiToast.success(context, 'Customer address updated');
      }
    } catch (e) {
      if (mounted) {
        ZerpaiToast.error(context, 'Failed to update address: $e');
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Address list overlay
  // ---------------------------------------------------------------------------

  void _closeAddressDropdownOverlay() {
    _addressDropdownOverlay?.remove();
    _addressDropdownOverlay = null;
  }

  void _showAddressDropdownList({
    required bool isBilling,
    required LayerLink link,
  }) {
    _closeAddressDropdownOverlay();
    final allAddresses = _getAllCustomerAddresses(_customer);
    if (allAddresses.isEmpty) {
      _showAddressDialog(isBilling: isBilling);
      return;
    }

    _addressDropdownOverlay = OverlayEntry(
      builder: (ctx) {
        return GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: _closeAddressDropdownOverlay,
          child: Stack(
            children: [
              const Positioned.fill(child: SizedBox.expand()),
              CompositedTransformFollower(
                link: link,
                showWhenUnlinked: false,
                targetAnchor: Alignment.bottomLeft,
                followerAnchor: Alignment.topLeft,
                offset: const Offset(0, 4),
                child: GestureDetector(
                  onTap: () {},
                  child: Material(
                    elevation: 8,
                    borderRadius: BorderRadius.circular(6),
                    color: Colors.white,
                    child: Container(
                      width: 340,
                      constraints: const BoxConstraints(maxHeight: 320),
                      decoration: BoxDecoration(
                        border: Border.all(color: AppTheme.borderColor),
                        borderRadius: BorderRadius.circular(6),
                        color: Colors.white,
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Flexible(
                            child: ListView.separated(
                              shrinkWrap: true,
                              padding: const EdgeInsets.all(8),
                              itemCount: allAddresses.length,
                              separatorBuilder: (_, __) =>
                                  const SizedBox(height: 8),
                              itemBuilder: (ctx, i) => _buildAddressCard(
                                address: allAddresses[i],
                                isBilling: isBilling,
                              ),
                            ),
                          ),
                          Divider(height: 1, color: AppTheme.borderColor),
                          InkWell(
                            onTap: () {
                              _closeAddressDropdownOverlay();
                              _showAddressDialog(
                                isBilling: isBilling,
                                isAdditional: true,
                              );
                            },
                            child: Container(
                              height: 40,
                              alignment: Alignment.center,
                              color: Colors.white,
                              child: const Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: [
                                  Icon(
                                    LucideIcons.plus,
                                    size: 14,
                                    color: AppTheme.primaryBlue,
                                  ),
                                  SizedBox(width: 6),
                                  Text(
                                    'New address',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontFamily: 'Inter',
                                      color: AppTheme.primaryBlue,
                                      fontWeight: FontWeight.w500,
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
            ],
          ),
        );
      },
    );
    Overlay.of(context).insert(_addressDropdownOverlay!);
  }

  Widget _buildAddressCard({
    required Map<String, dynamic> address,
    required bool isBilling,
  }) {
    final c = _customer;
    final attention = address['attention'] as String? ?? '';
    final street1 = address['street1'] as String? ?? '';
    final street2 = address['street2'] as String? ?? '';
    final city = address['city'] as String? ?? '';
    final state = address['state'] as String? ?? '';
    final zip = address['zip'] as String? ?? '';
    final country = address['country'] as String? ?? '';
    final phone = address['phone'] as String? ?? '';

    final countries = ref.read(countriesProvider(null)).valueOrNull ?? [];
    final countryMap = countries.firstWhere(
      (item) => item['id'] == country || item['shortCode'] == country,
      orElse: () => <String, String>{},
    );
    final countryName = countryMap['name'] ?? country;

    final states = country.isNotEmpty
        ? (ref.read(statesProvider(country)).valueOrNull ?? [])
        : [];
    final stateMap = states
        .where((item) => item['id'] == state || item['code'] == state)
        .firstOrNull;
    final stateName = stateMap != null ? stateMap['name'] as String : state;

    final isAddrBilling = address['address_type'] == 'billing';
    final isAddrShipping = address['address_type'] == 'shipping';

    // A billing-only card can't be edited from the shipping column, and vice
    // versa — editing it there would silently rewrite the other side.
    final canEdit = isBilling ? !(isAddrShipping && !isAddrBilling)
                              : !(isAddrBilling && !isAddrShipping);

    final activeAddress = {
      'attention': c.companyName ?? c.displayName,
      'street1':
          (isBilling ? c.billingAddressStreet1 : c.shippingAddressStreet1) ?? '',
      'street2':
          (isBilling ? c.billingAddressStreet2 : c.shippingAddressStreet2) ?? '',
      'city': (isBilling ? c.billingAddressCity : c.shippingAddressCity) ?? '',
      'state':
          (isBilling ? c.billingAddressStateId : c.shippingAddressStateId) ?? '',
      'zip': (isBilling ? c.billingAddressZip : c.shippingAddressZip) ?? '',
      'country': (isBilling
              ? c.billingAddressCountryId
              : c.shippingAddressCountryId) ??
          '',
      'phone': (isBilling ? c.billingAddressPhone : c.shippingAddressPhone) ?? '',
    };
    final isSelected = _areAddressesEqual(activeAddress, address);

    final lines = <String>[
      if (street1.isNotEmpty) street1,
      if (street2.isNotEmpty) street2,
      [city, stateName, zip].where((s) => s.isNotEmpty).join(', '),
      if (countryName.isNotEmpty) countryName,
      if (phone.isNotEmpty) 'Phone: $phone',
    ].where((l) => l.isNotEmpty).toList();

    bool isHovered = false;
    return StatefulBuilder(
      builder: (ctx, setSt) {
        final fg = isHovered
            ? Colors.white
            : (isSelected ? AppTheme.primaryBlue : AppTheme.textPrimary);
        return MouseRegion(
          onEnter: (_) => setSt(() => isHovered = true),
          onExit: (_) => setSt(() => isHovered = false),
          child: GestureDetector(
            onTap: () {
              _closeAddressDropdownOverlay();
              _saveAddress(addr: _normalizeAddress(address), isBilling: isBilling);
            },
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: isHovered
                    ? AppTheme.primaryBlue
                    : (isSelected
                        ? AppTheme.primaryBlue.withValues(alpha: 0.08)
                        : Colors.white),
                border: Border.all(
                  color: isHovered || isSelected
                      ? AppTheme.primaryBlue
                      : AppTheme.borderColor,
                ),
                borderRadius: BorderRadius.circular(6),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          attention.isNotEmpty
                              ? attention
                              : (isBilling
                                  ? 'Billing address'
                                  : 'Shipping address'),
                          style: TextStyle(
                            fontSize: 12,
                            fontFamily: 'Inter',
                            fontWeight: FontWeight.w600,
                            color: fg,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (isHovered && canEdit)
                        GestureDetector(
                          onTap: () {
                            _closeAddressDropdownOverlay();
                            _showAddressDialog(
                              isBilling: isBilling,
                              initialAddress: address,
                            );
                          },
                          child: const Icon(
                            LucideIcons.pencil,
                            size: 13,
                            color: Colors.white,
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  ...lines.map(
                    (l) => Text(
                      l,
                      style: TextStyle(
                        fontSize: 11,
                        fontFamily: 'Inter',
                        height: 1.4,
                        color: isHovered
                            ? Colors.white.withValues(alpha: 0.9)
                            : AppTheme.textSecondary,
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

  // ---------------------------------------------------------------------------
  // Add / edit dialog
  // ---------------------------------------------------------------------------

  void _showAddressDialog({
    required bool isBilling,
    Map<String, dynamic>? initialAddress,
    bool isAdditional = false,
  }) {
    final c = _customer;
    final hasAny = _hasBillingAddress(c) || _hasShippingAddress(c);

    final String title;
    if (initialAddress != null) {
      title = isBilling ? 'Billing Address' : 'Shipping Address';
    } else if (isAdditional && hasAny) {
      title = 'New Additional Address';
    } else {
      title = isBilling ? 'New Billing Address' : 'New Shipping Address';
    }

    showGeneralDialog(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'Address Dialog',
      barrierColor: Colors.black.withValues(alpha: 0.4),
      transitionDuration: const Duration(milliseconds: 200),
      pageBuilder: (ctx, _, __) {
        return AddressDialog(
          title: title,
          initialAddress: initialAddress ??
              {
                'companyName': c.companyName,
                'attention': '',
                'street1': '',
                'street2': '',
                'city': '',
                'zip': '',
                'phone': '',
                'country': '',
                'state': '',
              },
          onSave: (val) {
            // Editing an existing card writes back to the side that card
            // belongs to, not the column the dialog was opened from.
            final saveAsBilling = initialAddress != null
                ? initialAddress['address_type'] == 'billing'
                : isBilling;

            _saveAddress(
              addr: {
                'street1': val['street1'],
                'street2': val['street2'],
                'city': val['city'],
                'state': val['state'], // UUID for the API
                'zip': val['zip'],
                'country': val['country'], // UUID for the API
                'phone': val['phone'],
              },
              isBilling: saveAsBilling,
              // The UI reads names, the API takes UUIDs.
              stateLabel: val['stateName'] as String?,
              countryLabel: val['countryName'] as String?,
            );
          },
        );
      },
    );
  }

  // ---------------------------------------------------------------------------
  // Build
  // ---------------------------------------------------------------------------

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: _buildAddressColumn(
            label: 'BILLING ADDRESS',
            isBilling: true,
            link: _billingLink,
          ),
        ),
        SizedBox(width: widget.columnGap),
        Expanded(
          child: _buildAddressColumn(
            label: 'SHIPPING ADDRESS',
            isBilling: false,
            link: _shippingLink,
          ),
        ),
      ],
    );
  }

  Widget _buildAddressColumn({
    required String label,
    required bool isBilling,
    required LayerLink link,
  }) {
    final c = _customer;
    final hasAddress =
        isBilling ? _hasBillingAddress(c) : _hasShippingAddress(c);

    final country = isBilling
        ? c.billingAddressCountryId ?? ''
        : c.shippingAddressCountryId ?? '';
    final countries = ref.watch(countriesProvider(null)).valueOrNull ?? [];
    final countryName = countries.firstWhere(
          (item) => item['id'] == country || item['shortCode'] == country,
          orElse: () => <String, String>{},
        )['name'] ??
        country;

    final state =
        isBilling ? c.billingAddressStateId ?? '' : c.shippingAddressStateId ?? '';
    final states = country.isNotEmpty
        ? (ref.watch(statesProvider(country)).valueOrNull ?? [])
        : [];
    final stateName = states
            .where((item) => item['id'] == state || item['code'] == state)
            .firstOrNull?['name'] ??
        state;

    final lines = <String>[
      if (isBilling)
        ...[c.billingAddressStreet1 ?? '', c.billingAddressStreet2 ?? '']
      else
        ...[c.shippingAddressStreet1 ?? '', c.shippingAddressStreet2 ?? ''],
      [
        isBilling ? c.billingAddressCity ?? '' : c.shippingAddressCity ?? '',
        stateName,
        isBilling ? c.billingAddressZip ?? '' : c.shippingAddressZip ?? '',
      ].where((s) => s.isNotEmpty).join(', '),
      countryName,
      if (((isBilling ? c.billingAddressPhone : c.shippingAddressPhone) ?? '')
          .isNotEmpty)
        'Phone: ${isBilling ? c.billingAddressPhone : c.shippingAddressPhone}',
    ].where((l) => l.trim().isNotEmpty).toList();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 12,
                fontFamily: 'Inter',
                fontWeight: FontWeight.w600,
                color: AppTheme.textSecondary,
                letterSpacing: 0.5,
              ),
            ),
            const SizedBox(width: 6),
            CompositedTransformTarget(
              link: link,
              child: InkWell(
                onTap: () =>
                    _showAddressDropdownList(isBilling: isBilling, link: link),
                child: const Icon(
                  LucideIcons.pencil,
                  size: 12,
                  color: AppTheme.textSecondary,
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        if (!hasAddress)
          GestureDetector(
            onTap: () => _showAddressDialog(isBilling: isBilling),
            child: const Text(
              'New address',
              style: TextStyle(
                fontSize: 12,
                fontFamily: 'Inter',
                color: AppTheme.primaryBlue,
                fontWeight: FontWeight.w500,
              ),
            ),
          )
        else ...[
          Text(
            (c.companyName ?? '').trim().isNotEmpty
                ? c.companyName!.trim()
                : c.displayName,
            style: const TextStyle(
              fontSize: 13,
              fontFamily: 'Inter',
              fontWeight: FontWeight.w700,
              color: AppTheme.textPrimary,
            ),
          ),
          const SizedBox(height: 4),
          ...lines.map(
            (l) => Padding(
              padding: const EdgeInsets.only(bottom: 2),
              child: Text(
                l,
                style: const TextStyle(
                  fontSize: 12,
                  fontFamily: 'Inter',
                  height: 1.45,
                  color: AppTheme.textPrimary,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}
