// FILE: lib/modules/sales/customers/presentation/widgets/customer_gst_treatment_row.dart
//
// "GST Treatment: <value>" line with an edit pencil, for customer-bound sales
// documents (delivery challans, sales orders, invoices, credit notes).
//
// The pencil opens the Configure Tax Preferences popover. Changes always apply
// to the open document; they are written back to the customer record only when
// "Make it permanent?" is ticked, so a one-off treatment doesn't rewrite the
// customer's default.

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:zerpai_erp/core/theme/app_theme.dart';
import 'package:zerpai_erp/modules/sales/customers/data/models/sales_customer_model.dart';
import 'package:zerpai_erp/modules/sales/sales_orders/controllers/sales_order_controller.dart';
import 'package:zerpai_erp/shared/utils/zerpai_toast.dart';
import 'package:zerpai_erp/shared/widgets/inputs/custom_text_field.dart';
import 'package:zerpai_erp/shared/widgets/inputs/dropdown_input.dart';
import 'package:zerpai_erp/shared/widgets/z_button.dart';

/// The GST treatments a customer can be assigned, with the helper text shown
/// under each option in the picker.
const List<Map<String, String>> kGstTreatments = [
  {
    'label': 'Registered Business - Regular',
    'desc': 'Business that is registered under GST',
  },
  {
    'label': 'Registered Business - Composition',
    'desc': 'Business that is registered under the Composition Scheme in GST',
  },
  {
    'label': 'Unregistered Business',
    'desc': 'Business that has not been registered under GST',
  },
  {
    'label': 'Consumer',
    'desc':
        'Individual or business that is not registered and consumes goods/services',
  },
  {'label': 'Overseas', 'desc': 'Business located outside India'},
  {
    'label': 'Special Economic Zone (SEZ)',
    'desc': 'Business located in a SEZ unit or developer',
  },
  {
    'label': 'Deemed Export',
    'desc': 'Business involved in supply of goods to certain notified purposes',
  },
];

class CustomerGstTreatmentRow extends ConsumerStatefulWidget {
  const CustomerGstTreatmentRow({
    super.key,
    required this.customer,
    required this.onCustomerChanged,
    this.showGstin = true,
  });

  final SalesCustomer customer;

  /// Fired with the updated customer so the host page can recalculate taxes.
  final ValueChanged<SalesCustomer> onCustomerChanged;

  /// Whether to show the GSTIN line under the treatment line.
  final bool showGstin;

  @override
  ConsumerState<CustomerGstTreatmentRow> createState() =>
      _CustomerGstTreatmentRowState();
}

class _CustomerGstTreatmentRowState
    extends ConsumerState<CustomerGstTreatmentRow> {
  OverlayEntry? _overlay;
  final LayerLink _link = LayerLink();

  SalesCustomer get _customer => widget.customer;

  @override
  void dispose() {
    _removeOverlay();
    super.dispose();
  }

  void _removeOverlay() {
    _overlay?.remove();
    _overlay = null;
  }

  /// Customers created before GST treatment was captured have no stored value;
  /// fall back to what their GSTIN implies rather than showing nothing.
  String get _treatment {
    final stored = (_customer.gstTreatment ?? '').trim();
    if (stored.isNotEmpty) return stored;
    return (_customer.gstin ?? '').trim().isNotEmpty
        ? 'Registered Business - Regular'
        : 'Unregistered Business';
  }

  void _toggleOverlay() {
    if (_overlay != null) {
      _removeOverlay();
      setState(() {});
      return;
    }

    _overlay = OverlayEntry(
      builder: (ctx) => Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: () {
                _removeOverlay();
                setState(() {});
              },
              child: const SizedBox.expand(),
            ),
          ),
          CompositedTransformFollower(
            link: _link,
            showWhenUnlinked: false,
            offset: const Offset(-333, 20),
            child: Material(
              color: Colors.transparent,
              child: ConfigureTaxPreferencesPopover(
                initialGst: _treatment,
                initialGstin: _customer.gstin ?? '',
                onUpdate: _handleUpdate,
                onCancel: () {
                  _removeOverlay();
                  setState(() {});
                },
              ),
            ),
          ),
        ],
      ),
    );
    Overlay.of(context).insert(_overlay!);
    setState(() {});
  }

  Future<void> _handleUpdate(
    String newGst,
    String newGstin,
    bool isPermanent,
  ) async {
    _removeOverlay();
    widget.onCustomerChanged(
      _customer.copyWith(gstTreatment: newGst, gstin: newGstin),
    );

    if (!isPermanent) return;

    try {
      await ref.read(salesOrderControllerProvider.notifier).updateCustomer(
        _customer.id,
        {'gstTreatment': newGst, 'gstin': newGstin},
      );
      if (mounted) {
        ZerpaiToast.success(context, 'Tax preference updated');
      }
    } catch (e) {
      if (mounted) {
        ZerpaiToast.error(context, 'Failed to update tax preference: $e');
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final gstin = (_customer.gstin ?? '').trim();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            const Text(
              'GST Treatment: ',
              style: TextStyle(
                fontSize: 12,
                fontFamily: 'Inter',
                fontWeight: FontWeight.w500,
                color: AppTheme.textSecondary,
              ),
            ),
            Text(
              _treatment,
              style: const TextStyle(
                fontSize: 12,
                fontFamily: 'Inter',
                fontWeight: FontWeight.w700,
                color: AppTheme.textPrimary,
              ),
            ),
            const SizedBox(width: 6),
            CompositedTransformTarget(
              link: _link,
              child: InkWell(
                onTap: _toggleOverlay,
                child: const Icon(
                  LucideIcons.pencil,
                  size: 12,
                  color: AppTheme.primaryBlue,
                ),
              ),
            ),
          ],
        ),
        if (widget.showGstin && gstin.isNotEmpty) ...[
          const SizedBox(height: 8),
          Row(
            children: [
              const Text(
                'GSTIN: ',
                style: TextStyle(
                  fontSize: 12,
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w500,
                  color: AppTheme.textSecondary,
                ),
              ),
              Text(
                gstin.toUpperCase(),
                style: const TextStyle(
                  fontSize: 12,
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w700,
                  color: AppTheme.textPrimary,
                ),
              ),
            ],
          ),
        ],
      ],
    );
  }
}

/// Anchored popover for picking a customer's GST treatment and GSTIN.
class ConfigureTaxPreferencesPopover extends StatefulWidget {
  const ConfigureTaxPreferencesPopover({
    super.key,
    required this.initialGst,
    required this.initialGstin,
    required this.onUpdate,
    required this.onCancel,
  });

  final String initialGst;
  final String initialGstin;

  /// Called with (treatment, gstin, makePermanent).
  final void Function(String, String, bool) onUpdate;
  final VoidCallback onCancel;

  @override
  State<ConfigureTaxPreferencesPopover> createState() =>
      _ConfigureTaxPreferencesPopoverState();
}

class _ConfigureTaxPreferencesPopoverState
    extends State<ConfigureTaxPreferencesPopover> {
  late String _selectedTreatment;
  late final TextEditingController _gstinCtrl;
  bool _makePermanent = false;

  bool get _isRegistered => const {
        'Registered Business - Regular',
        'Registered Business - Composition',
        'Special Economic Zone (SEZ)',
        'Deemed Export',
      }.contains(_selectedTreatment);

  @override
  void initState() {
    super.initState();
    _selectedTreatment = widget.initialGst;
    _gstinCtrl = TextEditingController(text: widget.initialGstin);
  }

  @override
  void dispose() {
    _gstinCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        const Padding(
          padding: EdgeInsets.only(right: 34),
          child: CustomPaint(
            size: Size(14, 8),
            painter: _PopoverArrowPainter(),
          ),
        ),
        Container(
          width: 380,
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: AppTheme.borderColor),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.1),
                blurRadius: 10,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Configure Tax Preferences',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        fontFamily: 'Inter',
                        color: AppTheme.textPrimary,
                      ),
                    ),
                    GestureDetector(
                      onTap: widget.onCancel,
                      child: const Icon(
                        Icons.close,
                        size: 18,
                        color: AppTheme.errorRed,
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: AppTheme.borderColor),
              Padding(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'GST treatment',
                      style: TextStyle(
                        fontSize: 13,
                        fontFamily: 'Inter',
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    FormDropdown<Map<String, String>>(
                      height: 32,
                      value: kGstTreatments.firstWhere(
                        (t) => t['label'] == _selectedTreatment,
                        orElse: () => kGstTreatments[2],
                      ),
                      items: kGstTreatments,
                      showSearch: false,
                      fillColor: Colors.white,
                      displayStringForValue: (v) => v['label']!,
                      itemBuilder: (item, isSelected, isHovered) {
                        return Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 8,
                          ),
                          color: isHovered
                              ? AppTheme.primaryBlue
                              : (isSelected
                                  ? AppTheme.bgDisabled
                                  : Colors.transparent),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                item['label']!,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w500,
                                  fontFamily: 'Inter',
                                  color: isHovered
                                      ? Colors.white
                                      : AppTheme.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                item['desc']!,
                                style: TextStyle(
                                  fontSize: 11,
                                  fontFamily: 'Inter',
                                  color: isHovered
                                      ? Colors.white.withValues(alpha: 0.8)
                                      : AppTheme.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        );
                      },
                      onChanged: (val) {
                        if (val != null) {
                          setState(() => _selectedTreatment = val['label']!);
                        }
                      },
                    ),
                    if (_isRegistered) ...[
                      const SizedBox(height: 20),
                      const Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(text: 'GSTIN'),
                            TextSpan(text: '*'),
                          ],
                          style: TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w500,
                            fontFamily: 'Inter',
                            color: AppTheme.errorRed,
                          ),
                        ),
                      ),
                      const SizedBox(height: 8),
                      SizedBox(
                        height: 32,
                        child: CustomTextField(
                          controller: _gstinCtrl,
                          hintText: 'Enter GSTIN',
                        ),
                      ),
                    ],
                    const SizedBox(height: 20),
                    const Text(
                      'Make it permanent?',
                      style: TextStyle(
                        fontSize: 13,
                        fontFamily: 'Inter',
                        color: AppTheme.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Row(
                      children: [
                        SizedBox(
                          width: 18,
                          height: 18,
                          child: Checkbox(
                            value: _makePermanent,
                            onChanged: (val) =>
                                setState(() => _makePermanent = val ?? false),
                            activeColor: AppTheme.primaryBlue,
                            checkColor: Colors.white,
                            side: const BorderSide(color: AppTheme.borderColor),
                          ),
                        ),
                        const SizedBox(width: 10),
                        const Expanded(
                          child: Text(
                            'Use these settings for all future transactions of this customer.',
                            style: TextStyle(
                              fontSize: 12,
                              fontFamily: 'Inter',
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const Divider(height: 1, color: AppTheme.borderColor),
              Padding(
                padding: const EdgeInsets.all(16),
                child: Row(
                  children: [
                    ZButton.primary(
                      label: 'Update',
                      onPressed: () => widget.onUpdate(
                        _selectedTreatment,
                        _gstinCtrl.text.trim().toUpperCase(),
                        _makePermanent,
                      ),
                    ),
                    const SizedBox(width: 12),
                    ZButton.secondary(
                      label: 'Cancel',
                      onPressed: widget.onCancel,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PopoverArrowPainter extends CustomPainter {
  const _PopoverArrowPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final path = Path()
      ..moveTo(size.width / 2, 0)
      ..lineTo(0, size.height)
      ..lineTo(size.width, size.height)
      ..close();

    canvas.drawPath(path, Paint()..color = Colors.white);
    canvas.drawPath(
      path,
      Paint()
        ..color = AppTheme.borderColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
