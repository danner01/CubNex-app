import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../config/http/api_client.dart';
import '../../data/models/gamification_missions.dart';
import '../../data/models/gamification_summary.dart';
import 'gamification_state.dart';

class GamificationCubit extends Cubit<GamificationState> {
  GamificationCubit({required ApiClient apiClient})
    : _apiClient = apiClient,
      super(const GamificationState());

  final ApiClient _apiClient;

  Future<void> load({bool silent = false}) async {
    if (!silent) emit(state.copyWith(status: GamificationStatus.loading));

    // Ingreso diario: el servidor otorga los puntos una sola vez por dia.
    await _apiClient.post<dynamic>(
      '/gamificacion/misiones/ingreso_diario/completar',
    );

    final summaryResult = await _apiClient.get<GamificationSummary>(
      '/gamificacion/mis-puntos',
      parser: (json) => json is Map
          ? GamificationSummary.fromJson(Map<String, dynamic>.from(json))
          : const GamificationSummary(
              points: 0,
              level: 'bronce',
              totalPurchases: 0,
              totalReviews: 0,
            ),
    );
    final overviewResult = await _apiClient.get<MissionsOverview>(
      '/gamificacion/misiones',
      parser: (json) =>
          MissionsOverview.fromJson(Map<String, dynamic>.from(json as Map)),
    );

    if (!summaryResult.isSuccess || !overviewResult.isSuccess) {
      emit(
        state.copyWith(
          status: GamificationStatus.failure,
          message:
              summaryResult.error?.message ??
              overviewResult.error?.message ??
              'No se pudo cargar la gamificacion.',
        ),
      );
      return;
    }

    emit(
      state.copyWith(
        status: GamificationStatus.success,
        summary: summaryResult.data,
        overview: overviewResult.data,
      ),
    );
  }

  /// Completa una mision reportable por el cliente y recarga el progreso.
  Future<String?> completeMission(
    String key, {
    Map<String, dynamic>? data,
  }) async {
    final result = await _apiClient.post<Map<String, dynamic>>(
      '/gamificacion/misiones/$key/completar',
      data: data,
      parser: (json) =>
          json is Map ? Map<String, dynamic>.from(json) : const {},
    );
    if (!result.isSuccess) return result.error?.message;
    await load(silent: true);
    final body = result.data ?? const {};
    if (body['otorgado'] == true) return '+${body['puntos']} puntos';
    return switch (body['motivo']) {
      'limite_diario' => 'Ya alcanzaste el limite de hoy.',
      'ya_completada' || 'duplicado' => 'Mision ya completada.',
      _ => null,
    };
  }

  Future<String?> rateApp(int stars, String? comment, String version) async {
    final result = await _apiClient.post<Map<String, dynamic>>(
      '/gamificacion/calificar-apk',
      data: {
        'estrellas': stars,
        if (comment != null && comment.trim().isNotEmpty)
          'comentario': comment.trim(),
        'version': version,
      },
      parser: (json) =>
          json is Map ? Map<String, dynamic>.from(json) : const {},
    );
    if (!result.isSuccess) return result.error?.message;
    await load(silent: true);
    return null;
  }
}
