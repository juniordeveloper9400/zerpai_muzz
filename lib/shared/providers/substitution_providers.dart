import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'package:zerpai_erp/core/logging/app_logger.dart';

/// Substitutions recorded against one sales order, ready for display.
///
/// Substitutions are applied in the procurement demand pool, but the sales order
/// that raised the demand has to show them too — so the same swap reads the same
/// way on both sides of the app.
class SalesOrderSubstitutions {
  const SalesOrderSubstitutions({
    this.byItemId = const {},
    this.byProductId = const {},
  });

  /// Chain of replacement product names, keyed by `sales_order_items.id`.
  final Map<String, List<String>> byItemId;

  /// Same chains keyed by the original product id — the fallback for rows whose
  /// demand pool entry never captured a `sales_order_item_id`.
  final Map<String, List<String>> byProductId;

  bool get isEmpty => byItemId.isEmpty && byProductId.isEmpty;

  /// Chain for a sales order line: matched on the line first, product second.
  List<String> chainFor({String? salesOrderItemId, String? productId}) {
    if (salesOrderItemId != null) {
      final byItem = byItemId[salesOrderItemId];
      if (byItem != null) return byItem;
    }
    if (productId != null) {
      final byProduct = byProductId[productId];
      if (byProduct != null) return byProduct;
    }
    return const [];
  }
}

/// Active substitutions for a sales order, oldest first so a product substituted
/// more than once keeps its chain in order.
final salesOrderSubstitutionsProvider =
    FutureProvider.family<SalesOrderSubstitutions, String>((ref, salesOrderId) async {
  if (salesOrderId.isEmpty) return const SalesOrderSubstitutions();

  try {
    final res = await Supabase.instance.client
        .from('procurement_substitutions')
        .select('sales_order_item_id, original_product_id, '
            'products!substitute_product_id(product_name)')
        .eq('sales_order_id', salesOrderId)
        .eq('substitution_status', 'ACTIVE')
        .order('created_at');

    final byItemId = <String, List<String>>{};
    final byProductId = <String, List<String>>{};

    for (final row in (res as List<dynamic>)) {
      final map = row as Map<String, dynamic>;
      final name =
          (map['products'] as Map<String, dynamic>?)?['product_name'] as String?;
      if (name == null || name.isEmpty) continue;

      final itemId = map['sales_order_item_id'] as String?;
      if (itemId != null) byItemId.putIfAbsent(itemId, () => []).add(name);

      final productId = map['original_product_id'] as String?;
      if (productId != null) {
        byProductId.putIfAbsent(productId, () => []).add(name);
      }
    }

    return SalesOrderSubstitutions(byItemId: byItemId, byProductId: byProductId);
  } catch (e) {
    AppLogger.error('Failed to load sales order substitutions',
        error: e, module: 'Substitutions');
    return const SalesOrderSubstitutions();
  }
});
