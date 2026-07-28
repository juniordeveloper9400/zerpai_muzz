import 'package:supabase_flutter/supabase_flutter.dart';

/// A vendor credit as shown in the report list.
class VendorCreditListRow {
  const VendorCreditListRow({
    required this.id,
    required this.creditNoteNumber,
    required this.vendorName,
    required this.date,
    required this.status,
    required this.total,
    required this.balance,
    this.referenceNumber,
  });

  final String id;
  final String creditNoteNumber;
  final String vendorName;
  final DateTime date;

  /// Raw DB status (`draft`, `open`, `closed`, `void`).
  final String status;
  final double total;
  final double balance;
  final String? referenceNumber;

  /// Title-cased for display — the DB stores lowercase.
  String get statusLabel =>
      status.isEmpty ? '—' : status[0].toUpperCase() + status.substring(1);

  static double _num(dynamic v) => (v as num?)?.toDouble() ?? 0;

  factory VendorCreditListRow.fromRow(Map<String, dynamic> m) {
    final vendor = m['vendors'] as Map<String, dynamic>?;
    return VendorCreditListRow(
      id: m['id'] as String,
      creditNoteNumber: m['vendor_credit_number'] as String? ?? '—',
      vendorName: vendor?['display_name'] as String? ?? '—',
      date: DateTime.tryParse(m['vendor_credit_date'] as String? ?? '') ??
          DateTime.now(),
      status: (m['status'] as String? ?? 'draft').toLowerCase(),
      total: _num(m['total_amount']),
      // Credits are not applied to bills yet, so an open credit is fully
      // available and a closed/void one has nothing left.
      balance: (m['status'] as String? ?? 'draft').toLowerCase() == 'open' ||
              (m['status'] as String? ?? 'draft').toLowerCase() == 'draft'
          ? _num(m['total_amount'])
          : 0,
      referenceNumber: m['reference_number'] as String?,
    );
  }
}

/// Columns the list and detail queries share.
const String kVendorCreditSelect =
    'id, vendor_credit_number, vendor_credit_date, reference_number, subject, '
    'notes, status, subtotal, discount_amount, tax_amount, adjustment_amount, '
    'total_amount, vendor_id, '
    'vendors!fk_vendor_credit_vendor(display_name, gstin, company_name, '
    'source_of_supply)';

/// Loads every vendor credit for the report list, newest first.
Future<List<VendorCreditListRow>> fetchVendorCredits() async {
  final res = await Supabase.instance.client
      .from('vendor_credits')
      .select(kVendorCreditSelect)
      .order('created_at', ascending: false);

  return (res as List<dynamic>)
      .map((r) => VendorCreditListRow.fromRow(r as Map<String, dynamic>))
      .toList();
}

/// Deletes a credit. `vendor_credit_items` cascade on the FK.
Future<void> deleteVendorCredit(String id) async {
  await Supabase.instance.client.from('vendor_credits').delete().eq('id', id);
}

/// Next free `VC-#####` number.
Future<String> nextVendorCreditNumber() async {
  final res = await Supabase.instance.client
      .from('vendor_credits')
      .select('vendor_credit_number')
      .order('created_at', ascending: false)
      .limit(1);

  var next = 1;
  final rows = res as List<dynamic>;
  if (rows.isNotEmpty) {
    final last = (rows.first as Map<String, dynamic>)['vendor_credit_number']
            as String? ??
        '';
    final m = RegExp(r'(\d+)$').firstMatch(last);
    if (m != null) next = int.parse(m.group(1)!) + 1;
  }
  return 'VC-${next.toString().padLeft(5, '0')}';
}

/// One credit with its line items, for the detail panel and the PDF view.
class VendorCreditDetail {
  final String id;
  final String creditNoteNumber;
  final String referenceNumber;
  final DateTime date;
  final String vendorName;
  final String billingAddress;
  final String destinationOfSupply;
  final String sourceOfSupply;
  final String status;
  final double subtotal;
  final double taxAmount;
  final double shipping;
  final double adjustment;
  final double total;
  final double balance;
  final List<VendorCreditItem> items;

  const VendorCreditDetail({
    required this.id,
    required this.creditNoteNumber,
    required this.referenceNumber,
    required this.date,
    required this.vendorName,
    required this.billingAddress,
    required this.destinationOfSupply,
    required this.sourceOfSupply,
    required this.status,
    required this.subtotal,
    required this.taxAmount,
    required this.shipping,
    required this.adjustment,
    required this.total,
    required this.balance,
    required this.items,
  });
}

class VendorCreditItem {
  final String name;
  final String description;
  final double quantity;
  final double rate;
  final String taxRate;
  final double amount;

  const VendorCreditItem({
    required this.name,
    required this.description,
    required this.quantity,
    required this.rate,
    required this.taxRate,
    required this.amount,
  });
}

/// Loads one credit by its number (`VC-00001`), with items and vendor address.
///
/// Returns null when the number matches nothing — the pages render an explicit
/// empty state rather than inventing a placeholder credit.
Future<VendorCreditDetail?> fetchVendorCreditDetail(String creditNumber) async {
  final supabase = Supabase.instance.client;

  final head = await supabase
      .from('vendor_credits')
      .select(kVendorCreditSelect)
      .eq('vendor_credit_number', creditNumber)
      .maybeSingle();
  if (head == null) return null;

  final vendor = head['vendors'] as Map<String, dynamic>?;
  final id = head['id'] as String;

  final itemRows = await supabase
      .from('vendor_credit_items')
      .select('quantity, rate, tax_amount, line_total, remarks, '
          'products(product_name)')
      .eq('vendor_credit_id', id);

  final items = (itemRows as List<dynamic>).map((r) {
    final m = r as Map<String, dynamic>;
    final qty = VendorCreditListRow._num(m['quantity']);
    final rate = VendorCreditListRow._num(m['rate']);
    final tax = VendorCreditListRow._num(m['tax_amount']);
    final lineTotal = VendorCreditListRow._num(m['line_total']);
    final taxable = lineTotal - tax;
    return VendorCreditItem(
      name: (m['products'] as Map<String, dynamic>?)?['product_name']
              as String? ??
          '—',
      description: m['remarks'] as String? ?? '',
      quantity: qty,
      rate: rate,
      // The line stores an amount, not a rate — derive the percentage so the
      // detail panel can label it the way the create page did.
      taxRate: taxable > 0 && tax > 0
          ? '${(tax / taxable * 100).round()}% GST'
          : '—',
      amount: lineTotal,
    );
  }).toList();

  // Billing address lives on the vendor, not the credit.
  String billingAddress = '';
  final vendorId = head['vendor_id'] as String?;
  if (vendorId != null) {
    final addr = await supabase
        .from('vendor_addresses')
        .select('address_street, address_place, city, state, pincode, '
            'country_region, gstin')
        .eq('vendor_id', vendorId)
        .eq('is_default_billing', true)
        .maybeSingle();
    if (addr != null) {
      final cityState = [addr['city'], addr['state']]
          .whereType<String>()
          .where((s) => s.trim().isNotEmpty)
          .join(', ');
      final countryPin = [addr['country_region'], addr['pincode']]
          .whereType<String>()
          .where((s) => s.trim().isNotEmpty)
          .join(' - ');
      final gstin = addr['gstin'] as String? ?? vendor?['gstin'] as String?;
      billingAddress = [
        addr['address_street'],
        addr['address_place'],
        cityState,
        countryPin,
        if (gstin != null && gstin.isNotEmpty) 'GSTIN: $gstin',
      ]
          .whereType<String>()
          .where((s) => s.trim().isNotEmpty)
          .join('\n');
    }
  }

  final status = (head['status'] as String? ?? 'draft').toLowerCase();
  final total = VendorCreditListRow._num(head['total_amount']);

  return VendorCreditDetail(
    id: head['vendor_credit_number'] as String? ?? id,
    creditNoteNumber: head['vendor_credit_number'] as String? ?? '—',
    referenceNumber: head['reference_number'] as String? ?? '',
    date: DateTime.tryParse(head['vendor_credit_date'] as String? ?? '') ??
        DateTime.now(),
    vendorName: vendor?['display_name'] as String? ?? '—',
    billingAddress: billingAddress,
    sourceOfSupply: vendor?['source_of_supply'] as String? ?? '',
    // Not stored on the credit today; the create page captures it but has no
    // column for it, so leave it blank rather than guess.
    destinationOfSupply: '',
    status: status.isEmpty ? '—' : status[0].toUpperCase() + status.substring(1),
    subtotal: VendorCreditListRow._num(head['subtotal']),
    taxAmount: VendorCreditListRow._num(head['tax_amount']),
    shipping: 0,
    adjustment: VendorCreditListRow._num(head['adjustment_amount']),
    total: total,
    balance: status == 'open' || status == 'draft' ? total : 0,
    items: items,
  );
}
