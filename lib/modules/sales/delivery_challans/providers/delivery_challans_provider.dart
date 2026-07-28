// FILE: lib/modules/sales/delivery_challans/providers/delivery_challans_provider.dart

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:zerpai_erp/core/providers/entity_provider.dart';
import 'package:zerpai_erp/modules/sales/delivery_challans/data/models/delivery_challan_model.dart';
import 'package:zerpai_erp/modules/sales/delivery_challans/data/services/delivery_challan_api_service.dart';

final deliveryChallanApiServiceProvider = Provider<DeliveryChallanApiService>(
  (ref) => DeliveryChallanApiService(),
);

/// All challans for the active entity. Filtering and sorting stay client-side
/// in the report page; this is the unfiltered list.
final deliveryChallansProvider =
    FutureProvider<List<DeliveryChallan>>((ref) async {
  ref.watch(entityProvider); // Refetch when the org/branch scope changes.
  final api = ref.watch(deliveryChallanApiServiceProvider);
  return api.getChallans();
});

/// Next challan number for the series, e.g. `DC-00011`.
final deliveryChallanNextNumberProvider =
    FutureProvider.family<Map<String, dynamic>, String>((ref, prefix) async {
  ref.watch(entityProvider);
  final api = ref.watch(deliveryChallanApiServiceProvider);
  return api.getNextNumber(prefix: prefix);
});
