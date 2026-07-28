// FILE: lib/modules/sales/delivery_challans/presentation/widgets/delivery_challan_preferences_panel.dart
//
// Right slide-in panel opened from the Delivery Challans list "..." menu ->
// Preferences. Two tabs:
//   Preferences — default Terms & Conditions and Customer Notes for challans.
//   Fields      — custom field definitions.
//
// The host page owns which tab is showing and drives it from a query param, so
// the panel stays deep-linkable; this widget is presentation only.

import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:zerpai_erp/core/theme/app_theme.dart';
import 'package:zerpai_erp/shared/widgets/inputs/custom_text_field.dart';
import 'package:zerpai_erp/shared/widgets/z_button.dart';

enum DeliveryChallanPreferencesTab { preferences, fields }

/// Parses the `prefs` query param into a tab; null when the panel is closed.
DeliveryChallanPreferencesTab? deliveryChallanPreferencesTabFromParam(
  String? value,
) {
  switch (value) {
    case 'preferences':
      return DeliveryChallanPreferencesTab.preferences;
    case 'fields':
      return DeliveryChallanPreferencesTab.fields;
    default:
      return null;
  }
}

String deliveryChallanPreferencesTabToParam(
  DeliveryChallanPreferencesTab tab,
) =>
    tab == DeliveryChallanPreferencesTab.fields ? 'fields' : 'preferences';

class DeliveryChallanPreferencesPanel extends StatelessWidget {
  const DeliveryChallanPreferencesPanel({
    super.key,
    required this.tab,
    required this.termsController,
    required this.notesController,
    required this.onTabChanged,
    required this.onClose,
    required this.onSave,
    required this.onNewField,
    this.onAllPreferences,
    this.isSaving = false,
    this.customFieldsAvailable = false,
  });

  final DeliveryChallanPreferencesTab tab;
  final TextEditingController termsController;
  final TextEditingController notesController;
  final ValueChanged<DeliveryChallanPreferencesTab> onTabChanged;
  final VoidCallback onClose;
  final VoidCallback onSave;
  final VoidCallback onNewField;
  final VoidCallback? onAllPreferences;
  final bool isSaving;

  /// Custom fields are a paid capability; when false the Fields tab shows the
  /// plan notice instead of an editable list.
  final bool customFieldsAvailable;

  @override
  Widget build(BuildContext context) {
    final width = MediaQuery.of(context).size.width;

    return Positioned(
      top: 0,
      right: 0,
      bottom: 0,
      width: width < 820 ? width : 780,
      child: Material(
        elevation: 16,
        color: Colors.white,
        child: Container(
          decoration: const BoxDecoration(
            border: Border(
              left: BorderSide(color: AppTheme.borderColor, width: 1),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeader(),
              Expanded(
                child: tab == DeliveryChallanPreferencesTab.preferences
                    ? _buildPreferencesTab()
                    : _buildFieldsTab(),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          bottom: BorderSide(color: AppTheme.borderColor, width: 1),
        ),
      ),
      padding: const EdgeInsets.only(left: 24, right: 16),
      child: Row(
        children: [
          _buildTab('Preferences', DeliveryChallanPreferencesTab.preferences),
          const SizedBox(width: 8),
          _buildTab('Fields', DeliveryChallanPreferencesTab.fields),
          const Spacer(),
          if (onAllPreferences != null)
            TextButton(
              onPressed: onAllPreferences,
              child: const Text(
                'All Preferences',
                style: TextStyle(
                  fontSize: 13,
                  fontFamily: 'Inter',
                  fontWeight: FontWeight.w500,
                  color: AppTheme.primaryBlue,
                ),
              ),
            ),
          IconButton(
            onPressed: onClose,
            icon: const Icon(Icons.close, size: 18, color: AppTheme.errorRed),
            tooltip: 'Close',
          ),
        ],
      ),
    );
  }

  Widget _buildTab(String label, DeliveryChallanPreferencesTab value) {
    final isActive = tab == value;
    return InkWell(
      onTap: () => onTabChanged(value),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 16),
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 15,
                  fontFamily: 'Inter',
                  fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
                  color:
                      isActive ? AppTheme.textPrimary : AppTheme.textSecondary,
                ),
              ),
            ),
            Container(
              height: 3,
              width: 44,
              color: isActive ? AppTheme.primaryBlue : Colors.transparent,
            ),
          ],
        ),
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Preferences tab
  // ---------------------------------------------------------------------------

  Widget _buildPreferencesTab() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 24, 24, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _buildFieldLabel('Terms & Conditions'),
                const SizedBox(height: 10),
                CustomTextField(
                  controller: termsController,
                  maxLines: 9,
                  height: 220,
                  hintText: 'Terms shown on every delivery challan',
                ),
                const SizedBox(height: 28),
                _buildFieldLabel('Customer Notes'),
                const SizedBox(height: 10),
                CustomTextField(
                  controller: notesController,
                  maxLines: 9,
                  height: 220,
                  hintText: 'Notes shown on every delivery challan',
                ),
                const SizedBox(height: 24),
              ],
            ),
          ),
        ),
        const Divider(height: 1, color: AppTheme.borderColor),
        Padding(
          padding: const EdgeInsets.all(24),
          child: Row(
            children: [
              ZButton.primary(
                label: 'Save',
                loading: isSaving,
                onPressed: isSaving ? null : onSave,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFieldLabel(String label) {
    return Text(
      label,
      style: const TextStyle(
        fontSize: 16,
        fontFamily: 'Inter',
        fontWeight: FontWeight.w600,
        color: AppTheme.textPrimary,
      ),
    );
  }

  // ---------------------------------------------------------------------------
  // Fields tab
  // ---------------------------------------------------------------------------

  Widget _buildFieldsTab() {
    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 20, 24, 24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.center,
            children: [
              if (!customFieldsAvailable) const _PlanNotice(),
              const Spacer(),
              ZButton.primary(
                label: 'New',
                icon: LucideIcons.plus,
                onPressed: onNewField,
              ),
            ],
          ),
          const SizedBox(height: 20),
          _buildFieldsTableHeader(),
          const Expanded(
            child: Center(
              child: Padding(
                padding: EdgeInsets.symmetric(horizontal: 40, vertical: 24),
                child: Text(
                  "Do you have information that doesn't go under any existing "
                  'field? Go ahead and create a new field.',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 15,
                    fontFamily: 'Inter',
                    height: 1.5,
                    color: AppTheme.textSecondary,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFieldsTableHeader() {
    return Container(
      decoration: const BoxDecoration(
        color: AppTheme.bgLight,
        border: Border(
          bottom: BorderSide(color: AppTheme.borderColor, width: 1),
        ),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      child: const Row(
        children: [
          Expanded(flex: 3, child: _FieldsHeaderCell('Field Name')),
          Expanded(flex: 3, child: _FieldsHeaderCell('Data Type')),
          Expanded(flex: 2, child: _FieldsHeaderCell('Mandatory')),
          Expanded(flex: 3, child: _FieldsHeaderCell('Show In All PDFs')),
          Expanded(flex: 2, child: _FieldsHeaderCell('Status')),
        ],
      ),
    );
  }
}

class _FieldsHeaderCell extends StatelessWidget {
  const _FieldsHeaderCell(this.label);

  final String label;

  @override
  Widget build(BuildContext context) {
    return Text(
      label,
      style: const TextStyle(
        fontSize: 12,
        fontFamily: 'Inter',
        fontWeight: FontWeight.w600,
        color: AppTheme.textSecondary,
        letterSpacing: 0.4,
      ),
    );
  }
}

/// "Unavailable in your current plan" notice with the dashed underline.
class _PlanNotice extends StatelessWidget {
  const _PlanNotice();

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        const Text(
          'Unavailable in your current plan',
          style: TextStyle(
            fontSize: 14,
            fontFamily: 'Inter',
            fontWeight: FontWeight.w500,
            color: AppTheme.warningOrange,
          ),
        ),
        const SizedBox(height: 6),
        CustomPaint(
          size: const Size(300, 1),
          painter: _DashedLinePainter(),
        ),
      ],
    );
  }
}

class _DashedLinePainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = AppTheme.warningOrange
      ..strokeWidth = 1;
    const dash = 4.0;
    const gap = 4.0;
    for (double x = 0; x < size.width; x += dash + gap) {
      canvas.drawLine(Offset(x, 0), Offset(x + dash, 0), paint);
    }
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}
