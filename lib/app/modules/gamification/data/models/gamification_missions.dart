int _asInt(Object? value) {
  if (value is int) return value;
  if (value is num) return value.toInt();
  return int.tryParse('${value ?? ''}') ?? 0;
}

class LevelInfo {
  const LevelInfo({
    required this.key,
    required this.title,
    required this.minimumPoints,
    this.description,
  });

  final String key;
  final String title;
  final int minimumPoints;
  final String? description;

  factory LevelInfo.fromJson(Map<String, dynamic> json) => LevelInfo(
    key: '${json['nivel'] ?? 'bronce'}',
    title: '${json['titulo'] ?? json['nivel'] ?? ''}',
    minimumPoints: _asInt(json['puntos_minimos']),
    description: json['descripcion']?.toString(),
  );
}

class Mission {
  const Mission({
    required this.key,
    required this.title,
    required this.description,
    required this.category,
    required this.points,
    required this.done,
    required this.limit,
    required this.daily,
    required this.clientReportable,
  });

  final String key;
  final String title;
  final String description;
  final String category;
  final int points;
  final int done;
  final int limit;
  final bool daily;
  final bool clientReportable;

  bool get completed => done >= limit;

  factory Mission.fromJson(Map<String, dynamic> json) => Mission(
    key: '${json['clave'] ?? ''}',
    title: '${json['titulo'] ?? ''}',
    description: '${json['descripcion'] ?? ''}',
    category: '${json['categoria'] ?? 'comunidad'}',
    points: _asInt(json['puntos']),
    done: _asInt(json['completadas']),
    limit: _asInt(json['limite']) == 0 ? 1 : _asInt(json['limite']),
    daily: json['frecuencia'] == 'diaria',
    clientReportable: json['reportable_cliente'] == true,
  );
}

class Unlockable {
  const Unlockable({
    required this.key,
    required this.title,
    required this.description,
    required this.requiredLevel,
    required this.cost,
    required this.unlocked,
  });

  final String key;
  final String title;
  final String description;
  final String requiredLevel;
  final int cost;
  final bool unlocked;

  factory Unlockable.fromJson(Map<String, dynamic> json) => Unlockable(
    key: '${json['clave'] ?? ''}',
    title: '${json['titulo'] ?? ''}',
    description: '${json['descripcion'] ?? ''}',
    requiredLevel: '${json['nivel_minimo'] ?? 'bronce'}',
    cost: _asInt(json['costo_puntos']),
    unlocked: json['desbloqueado'] == true,
  );
}

class MissionsOverview {
  const MissionsOverview({
    required this.points,
    required this.availablePoints,
    required this.level,
    required this.levels,
    required this.missions,
    required this.unlockables,
    this.nextLevel,
    this.pointsToNext = 0,
  });

  final int points;
  final int availablePoints;
  final String level;
  final List<LevelInfo> levels;
  final List<Mission> missions;
  final List<Unlockable> unlockables;
  final LevelInfo? nextLevel;
  final int pointsToNext;

  LevelInfo? get currentLevel {
    for (final item in levels) {
      if (item.key == level) return item;
    }
    return null;
  }

  double get progress {
    final next = nextLevel;
    if (next == null) return 1;
    final min = currentLevel?.minimumPoints ?? 0;
    final span = next.minimumPoints - min;
    if (span <= 0) return 1;
    return ((points - min) / span).clamp(0.0, 1.0);
  }

  factory MissionsOverview.fromJson(Map<String, dynamic> json) {
    List<T> list<T>(Object? raw, T Function(Map<String, dynamic>) map) =>
        raw is List
        ? raw.whereType<Map>().map((e) => map(Map<String, dynamic>.from(e))).toList()
        : <T>[];
    final next = json['nivel_siguiente'];
    return MissionsOverview(
      points: _asInt(json['puntos_acumulados']),
      availablePoints: _asInt(json['puntos_disponibles']),
      level: '${json['nivel'] ?? 'bronce'}',
      levels: list(json['niveles'], LevelInfo.fromJson),
      missions: list(json['misiones'], Mission.fromJson),
      unlockables: list(json['permisos'], Unlockable.fromJson),
      nextLevel: next is Map
          ? LevelInfo.fromJson(Map<String, dynamic>.from(next))
          : null,
      pointsToNext: next is Map ? _asInt(next['faltan']) : 0,
    );
  }
}
