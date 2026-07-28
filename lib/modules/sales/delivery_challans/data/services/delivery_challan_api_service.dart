// FILE: lib/modules/sales/delivery_challans/data/services/delivery_challan_api_service.dart

import 'package:zerpai_erp/core/logging/app_logger.dart';
import 'package:zerpai_erp/shared/services/api_client.dart';
import 'package:zerpai_erp/modules/sales/delivery_challans/data/models/delivery_challan_model.dart';

class DeliveryChallanApiService {
  DeliveryChallanApiService({ApiClient? apiClient})
      : _apiClient = apiClient ?? ApiClient();

  final ApiClient _apiClient;

  static const _basePath = '/sales/delivery-challans';

  Future<List<DeliveryChallan>> getChallans({
    String? search,
    String? status,
    int? limit,
  }) async {
    try {
      final response = await _apiClient.get(
        _basePath,
        queryParameters: {
          if (search != null && search.isNotEmpty) 'search': search,
          if (status != null && status.isNotEmpty && status != 'All')
            'status': status.toLowerCase(),
          if (limit != null) 'limit': limit,
        },
      );

      final body = response.data;
      final List<dynamic> rows =
          body is List ? body : (body?['data'] as List<dynamic>? ?? []);
      return rows
          .map((e) => DeliveryChallan.fromJson(e as Map<String, dynamic>))
          .toList();
    } catch (e) {
      AppLogger.error(
        'Failed to fetch delivery challans',
        error: e,
        module: 'delivery_challans',
      );
      rethrow;
    }
  }

  Future<DeliveryChallan> getChallanById(String id) async {
    try {
      final response = await _apiClient.get('$_basePath/$id');
      final body = response.data;
      final json = body is Map<String, dynamic> && body.containsKey('data')
          ? body['data'] as Map<String, dynamic>
          : body as Map<String, dynamic>;
      return DeliveryChallan.fromJson(json);
    } catch (e) {
      AppLogger.error(
        'Failed to fetch delivery challan',
        error: e,
        module: 'delivery_challans',
        data: {'id': id},
      );
      rethrow;
    }
  }

  Future<DeliveryChallan> createChallan(DeliveryChallan challan) async {
    try {
      final response = await _apiClient.post(
        _basePath,
        data: challan.toCreateJson(),
      );
      final body = response.data;
      final json = body is Map<String, dynamic> && body.containsKey('data')
          ? body['data'] as Map<String, dynamic>
          : body as Map<String, dynamic>;
      return DeliveryChallan.fromJson(json);
    } catch (e) {
      AppLogger.error(
        'Failed to create delivery challan',
        error: e,
        module: 'delivery_challans',
      );
      rethrow;
    }
  }

  /// Next number in the series, e.g. `{prefix: 'DC-', nextNumber: 11,
  /// formatted: 'DC-00011'}`.
  Future<Map<String, dynamic>> getNextNumber({String prefix = 'DC-'}) async {
    final response = await _apiClient.get(
      '$_basePath/next-number',
      queryParameters: {'prefix': prefix},
    );
    return Map<String, dynamic>.from(response.data as Map);
  }

  Future<void> deleteChallan(String id) async {
    await _apiClient.delete('$_basePath/$id');
  }

  Future<DeliveryChallan> updateStatus(String id, String status) async {
    final response = await _apiClient.patch(
      '$_basePath/$id/status',
      data: {'status': status},
    );
    final body = response.data;
    final json = body is Map<String, dynamic> && body.containsKey('data')
        ? body['data'] as Map<String, dynamic>
        : body as Map<String, dynamic>;
    return DeliveryChallan.fromJson(json);
  }
}
