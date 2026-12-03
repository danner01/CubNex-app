import 'dart:async';

import '../../config/http/api_client.dart';
import '../../modules/gamification/data/models/gamification_missions.dart';
import '../../modules/gamification/data/models/gamification_summary.dart';

class LevelUpEvent {
  const LevelUpEvent({
    required this.overview,
    required this.levelKey,
    required this.levelTitle,
  });

  final MissionsOverview overview;
  final String levelKey;
  final String levelTitle;
}

/// Detecta subidas de nivel (nivel != nivel_celebrado en el perfil) y emite un
/// evento para que [LevelUpHost] muestre el modal de felicitacion una sola vez.
class LevelUpService {
  LevelUpService(this._api) {
    ApiClient.onMutationSuccess = scheduleCheck;
  }

  final ApiClient _api;
  final _controller = StreamController<LevelUpEvent>.broadcast();
  Timer? _debounce;
  bool _checking = false;
  DateTime _lastCheck = DateTime.fromMillisecondsSinceEpoch(0);

  Stream<LevelUpEvent> get events => _controller.stream;

  void scheduleCheck() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(seconds: 2), check);
  }

  Future<void> check({bool force = false}) async {
    if (_checking) return;
    if (!force &&
        DateTime.now().difference(_lastCheck) < const Duration(seconds: 4)) {
      return;
    }
    _checking = true;
    _lastCheck = DateTime.now();
    try {
      final summary = await _api.get<GamificationSummary>(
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
      final pending = summary.data?.pendingLevelUp;
      if (!summary.isSuccess || pending == null || pending.isEmpty) return;

      final overview = await _api.get<MissionsOverview>(
        '/gamificacion/misiones',
        parser: (json) =>
            MissionsOverview.fromJson(Map<String, dynamic>.from(json as Map)),
      );
      final data = overview.data;
      if (data == null) return;
      await _api.post<dynamic>('/gamificacion/nivel-celebrado');
      final title = data.levels
          .where((level) => level.key == data.level)
          .map((level) => level.title)
          .firstOrNull;
      if (!_controller.isClosed) {
        _controller.add(
          LevelUpEvent(
            overview: data,
            levelKey: data.level,
            levelTitle: title ?? data.level,
          ),
        );
      }
    } finally {
      _checking = false;
    }
  }

  void dispose() {
    _debounce?.cancel();
    _controller.close();
  }
}
