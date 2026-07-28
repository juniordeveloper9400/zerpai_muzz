// FILE: lib/modules/sales/delivery_challans/data/models/challan_row.dart
//
// View model over a `delivery_challans` record. The list and overview pages
// sort, filter and render these display strings; [source] carries the full
// record for anything that needs the typed values.

import 'package:intl/intl.dart';
import 'package:zerpai_erp/modules/sales/delivery_challans/data/models/delivery_challan_model.dart';

class ChallanRow {
  ChallanRow(this.source);

  final DeliveryChallan source;

  String get id => source.id ?? source.challanNumber;
  String get date => DateFormat('dd-MM-yyyy').format(source.challanDate);
  String get location => source.warehouseName ?? '';
  String get challanNumber => source.challanNumber;
  String get referenceNumber => source.referenceNumber ?? '';
  String get customerName => source.customerName ?? '';
  String get challanType => source.challanType;
  String get status => source.statusLabel.toUpperCase();
  String get invoiceStatus => source.invoiceStatusLabel.toUpperCase();
  double get amount => source.grandTotal;
  String get warehouseLocation => source.warehouseName ?? '';
  String get priceList => source.priceListName ?? '';
  String get notes => source.customerNotes ?? '';
  String get terms => source.termsConditions ?? '';
  String get placeOfSupply => source.placeOfSupply ?? '';
  double get subtotal => source.subtotal;
  double get taxTotal => source.taxTotal;
  double get adjustment => source.adjustmentAmount;
  List<DeliveryChallanItem> get items => source.items;
}
