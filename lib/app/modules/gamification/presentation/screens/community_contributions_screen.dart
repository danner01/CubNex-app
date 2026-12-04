import 'dart:async';

import 'package:flutter/material.dart';

import '../../../../config/http/api_client.dart';
import '../../../../config/injection/injection.dart';

/// Mis aportes a la comunidad (productos y precios) y tendencias por zona.
class CommunityContributionsScreen extends StatefulWidget {
  const CommunityContributionsScreen({super.key});

  @override
  State<CommunityContributionsScreen> createState() =>
      _CommunityContributionsScreenState();
}

class _CommunityContributionsScreenState
    extends State<CommunityContributionsScreen> {
  final ApiClient _api = sl<ApiClient>();
  Map<String, dynamic>? _data;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final res = await _api.get<Map<String, dynamic>>(
      '/comunidad/aportes',
      parser: (j) => Map<String, dynamic>.from(j as Map),
    );
    if (!mounted) return;
    setState(() {
      _loading = false;
      _data = res.data;
      _error = res.isSuccess ? null : res.error?.message;
    });
  }

  Future<void> _showTrends(String productId, String title) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _TrendsSheet(productId: productId, title: title),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final aportes = (_data?['aportes'] as List?) ?? const [];
    return Scaffold(
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
          children: [
            Padding(
              padding: const EdgeInsets.only(bottom: 10),
              child: Text(
                'Mis aportes',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w900,
                ),
              ),
            ),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(32),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              Text(_error!, style: TextStyle(color: theme.colorScheme.error))
            else ...[
              Card(
                margin: const EdgeInsets.symmetric(vertical: 3),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      const Icon(Icons.stars_rounded, size: 32),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${_data?['puntos_acumulados'] ?? 0} puntos'
                              '${_data?['nivel'] != null ? ' · Nivel ${_data!['nivel']}' : ''}',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w900,
                              ),
                            ),
                            Text('${aportes.length} aporte(s) recientes'),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 8),
              if (aportes.isEmpty)
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Aun no has aportado. Escanea un producto y usa '
                    '"Aportar precio / producto" para ganar puntos.',
                  ),
                ),
              for (final raw in aportes)
                Builder(
                  builder: (_) {
                    final a = Map<String, dynamic>.from(raw as Map);
                    final p = a['producto'] is Map
                        ? Map<String, dynamic>.from(a['producto'] as Map)
                        : <String, dynamic>{};
                    final title = [p['nombre'], p['marca']]
                        .where((e) => (e ?? '').toString().isNotEmpty)
                        .join(' · ');
                    final date = DateTime.tryParse('${a['created_at']}');
                    final img = p['imagen_url']?.toString();
                    return Card(
                      margin: const EdgeInsets.symmetric(vertical: 3),
                      child: ListTile(
                        onTap: p['id'] == null
                            ? null
                            : () => _showTrends(p['id'] as String, title),
                        leading: ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: SizedBox(
                            width: 44,
                            height: 44,
                            child: img == null || img.isEmpty
                                ? const Icon(Icons.inventory_2_outlined)
                                : Image.network(
                                    img,
                                    fit: BoxFit.cover,
                                    errorBuilder: (_, __, ___) =>
                                        const Icon(Icons.inventory_2_outlined),
                                  ),
                          ),
                        ),
                        title: Text(
                          title.isEmpty ? 'Producto' : title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        subtitle: Text(
                          [
                            if ((a['establecimiento'] ?? '')
                                .toString()
                                .isNotEmpty)
                              a['establecimiento'].toString(),
                            if (date != null)
                              '${date.toLocal().day.toString().padLeft(2, '0')}/'
                                  '${date.toLocal().month.toString().padLeft(2, '0')}/'
                                  '${date.toLocal().year}',
                          ].join(' · '),
                        ),
                        trailing: Text(
                          '${a['precio']} ${a['moneda']}',
                          style: const TextStyle(fontWeight: FontWeight.w900),
                        ),
                      ),
                    );
                  },
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TrendsSheet extends StatefulWidget {
  const _TrendsSheet({required this.productId, required this.title});

  final String productId;
  final String title;

  @override
  State<_TrendsSheet> createState() => _TrendsSheetState();
}

class _TrendsSheetState extends State<_TrendsSheet> {
  Map<String, dynamic>? _data;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  Future<void> _load() async {
    final res = await sl<ApiClient>().get<Map<String, dynamic>>(
      '/comunidad/tendencias',
      queryParameters: {'producto_comunitario_id': widget.productId},
      parser: (j) => Map<String, dynamic>.from(j as Map),
    );
    if (!mounted) return;
    setState(() {
      _loading = false;
      _data = res.data;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final serie = ((_data?['serie'] as List?) ?? const [])
        .map((e) => (e as Map)['precio'] as num)
        .toList();
    final zonas = (_data?['zonas'] as List?) ?? const [];
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
      child: _loading
          ? const SizedBox(
              height: 120,
              child: Center(child: CircularProgressIndicator()),
            )
          : SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    'Tendencia: ${widget.title}',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  const SizedBox(height: 12),
                  if (serie.length >= 2)
                    SizedBox(
                      height: 90,
                      width: double.infinity,
                      child: CustomPaint(
                        painter: _LinePainter(
                          serie.map((e) => e.toDouble()).toList(),
                          theme.colorScheme.primary,
                        ),
                      ),
                    )
                  else
                    const Text('Aun hay pocos datos para graficar.'),
                  const SizedBox(height: 12),
                  Text(
                    'Por zona',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w900,
                    ),
                  ),
                  for (final z in zonas)
                    Card(
                      margin: const EdgeInsets.symmetric(vertical: 3),
                      child: ListTile(
                        dense: true,
                        title: Text('${(z as Map)['zona']}'),
                        subtitle: Text(
                          '${z['observaciones']} aporte(s) · '
                          'min ${z['minimo']} / max ${z['maximo']}',
                        ),
                        trailing: Text(
                          '~${z['promedio']}',
                          style: const TextStyle(fontWeight: FontWeight.w900),
                        ),
                      ),
                    ),
                ],
              ),
            ),
    );
  }
}

class _LinePainter extends CustomPainter {
  _LinePainter(this.values, this.color);

  final List<double> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final min = values.reduce((a, b) => a < b ? a : b);
    final max = values.reduce((a, b) => a > b ? a : b);
    final range = (max - min) == 0 ? 1.0 : (max - min);
    final paint = Paint()
      ..color = color
      ..strokeWidth = 2.5
      ..style = PaintingStyle.stroke;
    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final x = size.width * i / (values.length - 1);
      final y = size.height - ((values[i] - min) / range) * (size.height - 8) - 4;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _LinePainter old) => old.values != values;
}
