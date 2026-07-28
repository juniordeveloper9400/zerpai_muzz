// FILE: lib/modules/sales/delivery_challans/data/models/delivery_challan_model.dart
//
// Mirrors the `delivery_challans` / `delivery_challan_items` tables.

class DeliveryChallanItem {
  const DeliveryChallanItem({
    this.id,
    required this.productId,
    this.lineNo,
    this.description,
    this.quantity = 0,
    this.focQuantity = 0,
    this.rate = 0,
    this.discountType = 'percentage',
    this.discountValue = 0,
    this.discountAmount = 0,
    this.taxId,
    this.taxPercentage = 0,
    this.taxableAmount = 0,
    this.taxAmount = 0,
    this.lineTotal = 0,
    this.hsnCode,
    this.productName,
  });

  final String? id;
  final String productId;
  final int? lineNo;
  final String? description;
  final double quantity;
  final double focQuantity;
  final double rate;

  /// 'percentage' or 'amount'.
  final String discountType;
  final double discountValue;
  final double discountAmount;
  final String? taxId;
  final double taxPercentage;
  final double taxableAmount;
  final double taxAmount;
  final double lineTotal;
  final String? hsnCode;

  /// Joined from `products` for display; not a column on the items table.
  final String? productName;

  static double _toDouble(dynamic v) =>
      v == null ? 0 : double.tryParse(v.toString()) ?? 0;

  factory DeliveryChallanItem.fromJson(Map<String, dynamic> json) {
    return DeliveryChallanItem(
      id: json['id']?.toString(),
      productId: json['product_id']?.toString() ?? '',
      lineNo: json['line_no'] is int
          ? json['line_no'] as int
          : int.tryParse('${json['line_no']}'),
      description: json['description']?.toString(),
      quantity: _toDouble(json['quantity']),
      focQuantity: _toDouble(json['foc_quantity']),
      rate: _toDouble(json['rate']),
      discountType: json['discount_type']?.toString() ?? 'percentage',
      discountValue: _toDouble(json['discount_value']),
      discountAmount: _toDouble(json['discount_amount']),
      taxId: json['tax_id']?.toString(),
      taxPercentage: _toDouble(json['tax_percentage']),
      taxableAmount: _toDouble(json['taxable_amount']),
      taxAmount: _toDouble(json['tax_amount']),
      lineTotal: _toDouble(json['line_total']),
      hsnCode: json['hsn_code']?.toString(),
      productName: json['product']?['product_name']?.toString(),
    );
  }

  Map<String, dynamic> toCreateJson() => {
        'product_id': productId,
        if (lineNo != null) 'line_no': lineNo,
        if (description != null && description!.isNotEmpty)
          'description': description,
        'quantity': quantity,
        'foc_quantity': focQuantity,
        'rate': rate,
        'discount_type': discountType,
        'discount_value': discountValue,
        'discount_amount': discountAmount,
        if (taxId != null) 'tax_id': taxId,
        'tax_percentage': taxPercentage,
        'taxable_amount': taxableAmount,
        'tax_amount': taxAmount,
        'line_total': lineTotal,
        if (hsnCode != null && hsnCode!.isNotEmpty) 'hsn_code': hsnCode,
      };
}

/// A file attached to a challan (`delivery_challan_attachments`). The file
/// itself lives in storage; [filePath] is its URL.
class DeliveryChallanAttachment {
  const DeliveryChallanAttachment({
    this.id,
    required this.fileName,
    required this.filePath,
    this.originalFileName,
    this.fileType,
    this.fileSize,
    this.uploadedAt,
  });

  final String? id;
  final String fileName;
  final String filePath;
  final String? originalFileName;
  final String? fileType;
  final int? fileSize;
  final DateTime? uploadedAt;

  factory DeliveryChallanAttachment.fromJson(Map<String, dynamic> json) {
    return DeliveryChallanAttachment(
      id: json['id']?.toString(),
      fileName: json['file_name']?.toString() ?? '',
      filePath: json['file_path']?.toString() ?? '',
      originalFileName: json['original_file_name']?.toString(),
      fileType: json['file_type']?.toString(),
      fileSize: json['file_size'] is int
          ? json['file_size'] as int
          : int.tryParse('${json['file_size']}'),
      uploadedAt: DateTime.tryParse('${json['uploaded_at']}'),
    );
  }

  Map<String, dynamic> toCreateJson() => {
        'file_name': fileName,
        'file_path': filePath,
        if (originalFileName != null) 'original_file_name': originalFileName,
        if (fileType != null) 'file_type': fileType,
        if (fileSize != null) 'file_size': fileSize,
      };
}

class DeliveryChallan {
  const DeliveryChallan({
    this.id,
    required this.customerId,
    required this.warehouseId,
    required this.challanNumber,
    required this.challanDate,
    required this.challanType,
    this.referenceNumber,
    this.priceListId,
    this.placeOfSupply,
    this.customerNotes,
    this.termsConditions,
    this.subtotal = 0,
    this.taxTotal = 0,
    this.adjustmentAmount = 0,
    this.roundOff = 0,
    this.grandTotal = 0,
    this.status = 'draft',
    this.isFullyInvoiced = false,
    this.items = const [],
    this.attachments = const [],
    this.customerName,
    this.warehouseName,
    this.priceListName,
    this.createdAt,
  });

  final String? id;
  final String customerId;
  final String warehouseId;
  final String challanNumber;
  final DateTime challanDate;
  final String challanType;
  final String? referenceNumber;
  final String? priceListId;
  final String? placeOfSupply;
  final String? customerNotes;
  final String? termsConditions;
  final double subtotal;
  final double taxTotal;
  final double adjustmentAmount;
  final double roundOff;
  final double grandTotal;

  /// draft | open | delivered | returned | invoiced
  final String status;
  final bool isFullyInvoiced;
  final List<DeliveryChallanItem> items;
  final List<DeliveryChallanAttachment> attachments;

  /// Joined for display; not columns on `delivery_challans`.
  final String? customerName;
  final String? warehouseName;
  final String? priceListName;
  final DateTime? createdAt;

  static double _toDouble(dynamic v) =>
      v == null ? 0 : double.tryParse(v.toString()) ?? 0;

  factory DeliveryChallan.fromJson(Map<String, dynamic> json) {
    final customer = json['customer'] as Map<String, dynamic>?;
    final warehouse = json['warehouse'] as Map<String, dynamic>?;

    return DeliveryChallan(
      id: json['id']?.toString(),
      customerId: json['customer_id']?.toString() ?? '',
      warehouseId: json['warehouse_id']?.toString() ?? '',
      challanNumber: json['challan_number']?.toString() ?? '',
      challanDate:
          DateTime.tryParse('${json['challan_date']}') ?? DateTime.now(),
      challanType: json['challan_type']?.toString() ?? '',
      referenceNumber: json['reference_number']?.toString(),
      priceListId: json['price_list_id']?.toString(),
      placeOfSupply: json['place_of_supply']?.toString(),
      customerNotes: json['customer_notes']?.toString(),
      termsConditions: json['terms_conditions']?.toString(),
      subtotal: _toDouble(json['subtotal']),
      taxTotal: _toDouble(json['tax_total']),
      adjustmentAmount: _toDouble(json['adjustment_amount']),
      roundOff: _toDouble(json['round_off']),
      grandTotal: _toDouble(json['grand_total']),
      status: json['status']?.toString() ?? 'draft',
      isFullyInvoiced: json['is_fully_invoiced'] == true,
      items: (json['items'] as List<dynamic>? ?? [])
          .map((e) => DeliveryChallanItem.fromJson(e as Map<String, dynamic>))
          .toList(),
      attachments: (json['attachments'] as List<dynamic>? ?? [])
          .map(
            (e) =>
                DeliveryChallanAttachment.fromJson(e as Map<String, dynamic>),
          )
          .toList(),
      customerName: (customer?['company_name'] ?? customer?['display_name'])
          ?.toString(),
      warehouseName: warehouse?['name']?.toString(),
      priceListName:
          (json['price_list'] as Map<String, dynamic>?)?['name']?.toString(),
      createdAt: DateTime.tryParse('${json['created_at']}'),
    );
  }

  /// Body for POST /sales/delivery-challans. `entity_id` is resolved from the
  /// tenant context server-side and must not be sent.
  Map<String, dynamic> toCreateJson() => {
        'customer_id': customerId,
        'warehouse_id': warehouseId,
        'challan_number': challanNumber,
        'challan_date': challanDate.toIso8601String().split('T').first,
        'challan_type': challanType,
        if (referenceNumber != null && referenceNumber!.isNotEmpty)
          'reference_number': referenceNumber,
        if (priceListId != null) 'price_list_id': priceListId,
        if (placeOfSupply != null && placeOfSupply!.isNotEmpty)
          'place_of_supply': placeOfSupply,
        if (customerNotes != null && customerNotes!.isNotEmpty)
          'customer_notes': customerNotes,
        if (termsConditions != null && termsConditions!.isNotEmpty)
          'terms_conditions': termsConditions,
        'subtotal': subtotal,
        'tax_total': taxTotal,
        'adjustment_amount': adjustmentAmount,
        'round_off': roundOff,
        'grand_total': grandTotal,
        'status': status,
        'items': items.map((i) => i.toCreateJson()).toList(),
        if (attachments.isNotEmpty)
          'attachments': attachments.map((a) => a.toCreateJson()).toList(),
      };

  /// UI label for [status]. Values mirror the `delivery_challans_status_check`
  /// constraint.
  String get statusLabel => statusLabelFor(status);

  /// Display label for a raw `delivery_challans.status` value. The DB has no
  /// 'open' status; 'approved' is the confirmed-but-not-yet-delivered state,
  /// shown as "Open" to match the document lifecycle.
  static String statusLabelFor(String status) => switch (status) {
        'draft' => 'Draft',
        'approved' => 'Open',
        'dispatched' => 'Dispatched',
        'delivered' => 'Delivered',
        'partially_invoiced' => 'Partially Invoiced',
        'invoiced' => 'Invoiced',
        'returned' => 'Returned',
        'cancelled' => 'Cancelled',
        'void' => 'Void',
        _ => status,
      };

  String get invoiceStatusLabel => switch (status) {
        'invoiced' => 'Invoiced',
        'partially_invoiced' => 'Partially Invoiced',
        _ => isFullyInvoiced ? 'Invoiced' : 'Not Invoiced',
      };
}
