import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'package:zerpai_erp/modules/purchases/vendor_credits/models/vendor_credit_models.dart';

/// Every vendor credit, newest first — backs the report list.
final vendorCreditListProvider =
    FutureProvider.autoDispose<List<VendorCreditListRow>>((ref) async {
  return fetchVendorCredits();
});

/// One credit by number (`VC-00001`). Null when it doesn't exist.
final vendorCreditDetailProvider = FutureProvider.autoDispose
    .family<VendorCreditDetail?, String>((ref, creditNumber) async {
  return fetchVendorCreditDetail(creditNumber);
});
