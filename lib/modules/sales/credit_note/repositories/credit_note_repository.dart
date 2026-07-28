import 'package:zerpai_erp/core/constants/api_endpoints.dart';
import 'package:zerpai_erp/core/logging/app_logger.dart';
import 'package:zerpai_erp/modules/sales/credit_note/models/credit_note_model.dart';
import 'package:zerpai_erp/shared/services/api_client.dart';

abstract class CreditNoteRepository {
  Future<List<CreditNoteModel>> getCreditNotes({
    int page = 1,
    int limit = 100,
    String? search,
    String? status,
  });

  Future<String?> createCreditNote(Map<String, dynamic> payload);

  /// Loads a single credit note with its customer and line items, for editing.
  Future<CreditNoteModel> getCreditNote(String id);

  /// Replaces the note's header and full line set. The server reposts the
  /// accounting ledger to match.
  Future<void> updateCreditNote(String id, Map<String, dynamic> payload);

  /// Deletes the note along with its line items and posted ledger entries. The
  /// server owns the cascade; this is a single call.
  Future<void> deleteCreditNote(String id);
}

class CreditNoteRepositoryImpl implements CreditNoteRepository {
  CreditNoteRepositoryImpl(this._apiClient);
  final ApiClient _apiClient;

  @override
  Future<List<CreditNoteModel>> getCreditNotes({
    int page = 1,
    int limit = 100,
    String? search,
    String? status,
  }) async {
    final response = await _apiClient.get(
      ApiEndpoints.creditNotes,
      queryParameters: {
        'page': page,
        'limit': limit,
        if (search != null && search.isNotEmpty) 'search': search,
        if (status != null &&
            status.isNotEmpty &&
            status.toLowerCase() != 'all')
          'status': status,
      },
    );
    final data = response.data;
    final List<dynamic> list = data is List
        ? data
        : (data['data'] as List<dynamic>? ?? const []);
    return list
        .whereType<Map<String, dynamic>>()
        .map(CreditNoteModel.fromJson)
        .toList();
  }

  @override
  Future<String?> createCreditNote(Map<String, dynamic> payload) async {
    try {
      final response = await _apiClient.post(
        ApiEndpoints.creditNotes,
        data: payload,
      );
      final body = response.data as Map<String, dynamic>;
      return body['id'] as String?;
    } catch (e, st) {
      AppLogger.error(
        'Failed to create credit note',
        error: e,
        stackTrace: st,
        module: 'credit_note',
      );
      rethrow;
    }
  }

  @override
  Future<CreditNoteModel> getCreditNote(String id) async {
    try {
      final response = await _apiClient.get(ApiEndpoints.creditNoteById(id));
      final raw = response.data;
      final map = raw is Map<String, dynamic>
          ? (raw.containsKey('data') && raw['data'] is Map<String, dynamic>
              ? raw['data'] as Map<String, dynamic>
              : raw)
          : <String, dynamic>{};
      return CreditNoteModel.fromJson(map);
    } catch (e, st) {
      AppLogger.error(
        'Failed to load credit note',
        error: e,
        stackTrace: st,
        module: 'credit_note',
      );
      rethrow;
    }
  }

  @override
  Future<void> updateCreditNote(String id, Map<String, dynamic> payload) async {
    try {
      await _apiClient.put(ApiEndpoints.creditNoteUpdate(id), data: payload);
    } catch (e, st) {
      AppLogger.error(
        'Failed to update credit note',
        error: e,
        stackTrace: st,
        module: 'credit_note',
      );
      rethrow;
    }
  }

  @override
  Future<void> deleteCreditNote(String id) async {
    try {
      await _apiClient.delete(ApiEndpoints.creditNoteById(id));
    } catch (e, st) {
      AppLogger.error(
        'Failed to delete credit note',
        error: e,
        stackTrace: st,
        module: 'credit_note',
      );
      rethrow;
    }
  }
}
