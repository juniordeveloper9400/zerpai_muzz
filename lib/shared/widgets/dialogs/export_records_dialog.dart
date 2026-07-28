// FILE: lib/shared/widgets/dialogs/export_records_dialog.dart
//
// Shared "Export <Module>" dialog for list/report pages. Collects the export
// options and pops an [ExportRecordsRequest]; the caller performs the export.

import 'package:flutter/material.dart';
import 'package:lucide_icons/lucide_icons.dart';
import 'package:zerpai_erp/core/theme/app_theme.dart';
import 'package:zerpai_erp/shared/widgets/inputs/custom_text_field.dart';
import 'package:zerpai_erp/shared/widgets/inputs/dropdown_input.dart';
import 'package:zerpai_erp/shared/widgets/z_button.dart';

/// Decimal groupings offered in the Decimal Format dropdown.
const List<String> kExportDecimalFormats = [
  '1234567.89',
  '1,234,567.89',
  '1.234.567,89',
  '1 234 567.89',
];

enum ExportPeriod { all, specificPeriod }

enum ExportFileFormat { csv, xls, xlsx }

/// What the user asked for. The caller owns actually producing the file.
class ExportRecordsRequest {
  const ExportRecordsRequest({
    required this.module,
    required this.period,
    required this.decimalFormat,
    required this.fileFormat,
    this.password,
  });

  final String module;
  final ExportPeriod period;
  final String decimalFormat;
  final ExportFileFormat fileFormat;

  /// Null when no file protection password was entered.
  final String? password;
}

/// Shows the export dialog. [moduleLabel] is the plural, Title Case module name
/// ("Delivery Challans"); it drives the title and the "All <module>" option.
/// [modules] defaults to just [moduleLabel].
Future<ExportRecordsRequest?> showExportRecordsDialog(
  BuildContext context, {
  required String moduleLabel,
  List<String>? modules,
  VoidCallback? onBackupData,
}) {
  return showGeneralDialog<ExportRecordsRequest>(
    context: context,
    barrierDismissible: true,
    barrierLabel: 'Export $moduleLabel',
    barrierColor: Colors.black54,
    transitionDuration: const Duration(milliseconds: 180),
    pageBuilder: (ctx, _, __) => _ExportRecordsDialog(
      moduleLabel: moduleLabel,
      modules: modules ?? [moduleLabel],
      onBackupData: onBackupData,
    ),
  );
}

class _ExportRecordsDialog extends StatefulWidget {
  const _ExportRecordsDialog({
    required this.moduleLabel,
    required this.modules,
    this.onBackupData,
  });

  final String moduleLabel;
  final List<String> modules;
  final VoidCallback? onBackupData;

  @override
  State<_ExportRecordsDialog> createState() => _ExportRecordsDialogState();
}

class _ExportRecordsDialogState extends State<_ExportRecordsDialog> {
  late String _module = widget.modules.first;
  ExportPeriod _period = ExportPeriod.all;
  String _decimalFormat = kExportDecimalFormats.first;
  ExportFileFormat _fileFormat = ExportFileFormat.csv;
  final TextEditingController _passwordCtrl = TextEditingController();
  bool _obscurePassword = true;

  @override
  void dispose() {
    _passwordCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final password = _passwordCtrl.text.trim();
    Navigator.of(context).pop(
      ExportRecordsRequest(
        module: _module,
        period: _period,
        decimalFormat: _decimalFormat,
        fileFormat: _fileFormat,
        password: password.isEmpty ? null : password,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: false,
      child: Align(
        alignment: Alignment.topCenter,
        child: Padding(
          padding: const EdgeInsets.only(top: 0, bottom: 24),
          child: Material(
            elevation: 18,
            color: Colors.white,
            borderRadius: BorderRadius.circular(6),
            clipBehavior: Clip.antiAlias,
            child: ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: 820,
                maxHeight: MediaQuery.of(context).size.height * 0.9,
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildHeader(),
                  Flexible(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
                      child: _buildBody(),
                    ),
                  ),
                  const Divider(height: 1, color: AppTheme.borderColor),
                  _buildFooter(),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeader() {
    return Container(
      padding: const EdgeInsets.fromLTRB(24, 12, 12, 12),
      decoration: const BoxDecoration(
        color: AppTheme.bgLight,
        border: Border(bottom: BorderSide(color: AppTheme.borderColor)),
      ),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'Export ${widget.moduleLabel}',
              style: const TextStyle(
                fontSize: 16,
                fontFamily: 'Inter',
                fontWeight: FontWeight.w600,
                color: AppTheme.textPrimary,
              ),
            ),
          ),
          IconButton(
            icon: const Icon(Icons.close, size: 18, color: AppTheme.errorRed),
            onPressed: () => Navigator.of(context).pop(),
            tooltip: 'Close',
          ),
        ],
      ),
    );
  }

  Widget _buildBody() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildInfoBox(),
        const SizedBox(height: 24),
        const _Label('Module', isRequired: true),
        const SizedBox(height: 8),
        SizedBox(
          width: 370,
          child: FormDropdown<String>(
            value: _module,
            items: widget.modules,
            height: 40,
            showSearch: false,
            displayStringForValue: (v) => v,
            onChanged: (v) {
              if (v != null) setState(() => _module = v);
            },
          ),
        ),
        const SizedBox(height: 20),
        const Divider(height: 1, color: AppTheme.borderColor),
        const SizedBox(height: 16),
        RadioGroup<ExportPeriod>(
          groupValue: _period,
          onChanged: (v) {
            if (v != null) setState(() => _period = v);
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildRadioRow<ExportPeriod>(
                value: ExportPeriod.all,
                label: 'All ${widget.moduleLabel}',
                onSelect: () => setState(() => _period = ExportPeriod.all),
              ),
              _buildRadioRow<ExportPeriod>(
                value: ExportPeriod.specificPeriod,
                label: 'Specific period',
                onSelect: () =>
                    setState(() => _period = ExportPeriod.specificPeriod),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        const _Label('Decimal Format', isRequired: true),
        const SizedBox(height: 8),
        SizedBox(
          width: 370,
          child: FormDropdown<String>(
            value: _decimalFormat,
            items: kExportDecimalFormats,
            height: 40,
            showSearch: false,
            displayStringForValue: (v) => v,
            onChanged: (v) {
              if (v != null) setState(() => _decimalFormat = v);
            },
          ),
        ),
        const SizedBox(height: 20),
        const _Label('Export File Format', isRequired: true),
        const SizedBox(height: 8),
        RadioGroup<ExportFileFormat>(
          groupValue: _fileFormat,
          onChanged: (v) {
            if (v != null) setState(() => _fileFormat = v);
          },
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              _buildRadioRow<ExportFileFormat>(
                value: ExportFileFormat.csv,
                label: 'CSV (comma separated value)',
                onSelect: () =>
                    setState(() => _fileFormat = ExportFileFormat.csv),
              ),
              _buildRadioRow<ExportFileFormat>(
                value: ExportFileFormat.xls,
                label: 'XLS (Microsoft Excel 1997-2004 compatible)',
                onSelect: () =>
                    setState(() => _fileFormat = ExportFileFormat.xls),
              ),
              _buildRadioRow<ExportFileFormat>(
                value: ExportFileFormat.xlsx,
                label: 'XLSX (Microsoft Excel)',
                onSelect: () =>
                    setState(() => _fileFormat = ExportFileFormat.xlsx),
              ),
            ],
          ),
        ),
        const SizedBox(height: 20),
        const _Label('File Protection Password'),
        const SizedBox(height: 8),
        SizedBox(
          width: 370,
          child: CustomTextField(
            controller: _passwordCtrl,
            height: 40,
            obscureText: _obscurePassword,
            suffixWidget: InkWell(
              onTap: () =>
                  setState(() => _obscurePassword = !_obscurePassword),
              child: Icon(
                _obscurePassword ? LucideIcons.eye : LucideIcons.eyeOff,
                size: 16,
                color: AppTheme.textSecondary,
              ),
            ),
          ),
        ),
        const SizedBox(height: 8),
        const SizedBox(
          width: 380,
          child: Text(
            'Your password must be at least 12 characters and include one '
            'uppercase letter, lowercase letter, number, and special character.',
            style: TextStyle(
              fontSize: 12,
              fontFamily: 'Inter',
              height: 1.5,
              color: AppTheme.textSecondary,
            ),
          ),
        ),
        const SizedBox(height: 20),
        _buildNote(),
      ],
    );
  }

  Widget _buildInfoBox() {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        color: AppTheme.primaryBlue.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Row(
        children: [
          const Icon(LucideIcons.info, size: 16, color: AppTheme.primaryBlue),
          const SizedBox(width: 12),
          Expanded(
            child: Text(
              'You can export your data from Zerpai in CSV, XLS or XLSX format.',
              style: const TextStyle(
                fontSize: 13,
                fontFamily: 'Inter',
                color: AppTheme.textPrimary,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildNote() {
    return Text.rich(
      TextSpan(
        style: const TextStyle(
          fontSize: 12,
          fontFamily: 'Inter',
          height: 1.5,
          color: AppTheme.textSecondary,
        ),
        children: [
          const TextSpan(
            text: 'Note: ',
            style: TextStyle(
              fontWeight: FontWeight.w600,
              color: AppTheme.textPrimary,
            ),
          ),
          const TextSpan(
            text:
                'You can export only the first 25,000 rows. If you have more '
                'rows, please initiate a backup for the data in your Zerpai '
                'organization, and download it. ',
          ),
          if (widget.onBackupData != null)
            WidgetSpan(
              alignment: PlaceholderAlignment.middle,
              child: InkWell(
                onTap: widget.onBackupData,
                child: const Text(
                  'Backup your data',
                  style: TextStyle(
                    fontSize: 12,
                    fontFamily: 'Inter',
                    fontWeight: FontWeight.w500,
                    color: AppTheme.primaryBlue,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  /// Radios are blue + white by house rule, so the fill is set explicitly
  /// rather than inherited from the branding-accent radio theme.
  Widget _buildRadioRow<T>({
    required T value,
    required String label,
    required VoidCallback onSelect,
  }) {
    return InkWell(
      onTap: onSelect,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 20,
              height: 20,
              child: Radio<T>(
                value: value,
                fillColor: WidgetStateProperty.resolveWith(
                  (states) => states.contains(WidgetState.selected)
                      ? AppTheme.primaryBlue
                      : AppTheme.borderColorDark,
                ),
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
              ),
            ),
            const SizedBox(width: 10),
            Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                fontFamily: 'Inter',
                color: AppTheme.textPrimary,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFooter() {
    return Padding(
      padding: const EdgeInsets.all(20),
      child: Row(
        children: [
          ZButton.primary(label: 'Export', onPressed: _submit),
          const SizedBox(width: 12),
          ZButton.secondary(
            label: 'Cancel',
            onPressed: () => Navigator.of(context).pop(),
          ),
        ],
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text, {this.isRequired = false});

  final String text;
  final bool isRequired;

  @override
  Widget build(BuildContext context) {
    return Text.rich(
      TextSpan(
        text: text,
        style: TextStyle(
          fontSize: 13,
          fontFamily: 'Inter',
          fontWeight: FontWeight.w500,
          color: isRequired ? AppTheme.errorRed : AppTheme.textPrimary,
        ),
        children: [
          if (isRequired)
            const TextSpan(
              text: '*',
              style: TextStyle(color: AppTheme.errorRed),
            ),
        ],
      ),
    );
  }
}
