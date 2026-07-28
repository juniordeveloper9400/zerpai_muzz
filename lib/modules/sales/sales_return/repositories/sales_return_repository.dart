import '../models/sales_return_model.dart';

abstract class SalesReturnRepository {
  Future<List<SalesReturn>> getSalesReturns({
    int page,
    int limit,
    String? search,
    String? status,
  });
  Future<String> getNextRmaNumber({String prefix});
  Future<SalesReturn> createSalesReturn(CreateSalesReturnPayload payload);

  /// Replaces an existing return's header and its full line set.
  Future<SalesReturn> updateSalesReturn(
    String id,
    CreateSalesReturnPayload payload,
  );
  Future<SalesReturnReceive> createReceive(
      String salesReturnId, CreateReceivePayload payload);
  Future<List<SalesReturnReceive>> getReceives(String salesReturnId);
  Future<void> deleteReceive(String salesReturnId, String receiveId);

  /// Deletes the return along with its line items and any receives. The server
  /// owns the cascade; this is a single call.
  Future<void> deleteSalesReturn(String id);
}
