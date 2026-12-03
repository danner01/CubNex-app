import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../../config/http/api_client.dart';
import '../../../../config/injection/injection.dart';
import '../../../../config/routes/app_routes.dart';
import '../../../business/data/models/product_label_detection.dart';

Future<({double lat, double lng})?> _currentLocation() async {
  try {
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
    }
    if (permission == LocationPermission.denied ||
        permission == LocationPermission.deniedForever) {
      return null;
    }
    final p = await Geolocator.getCurrentPosition(
      locationSettings: const LocationSettings(
        accuracy: LocationAccuracy.high,
        timeLimit: Duration(seconds: 8),
      ),
    );
    return (lat: p.latitude, lng: p.longitude);
  } on Object {
    return null;
  }
}

String _fmtKm(num? km) {
  if (km == null) return '';
  return km < 1 ? '${(km * 1000).round()} m' : '${km.toStringAsFixed(1)} km';
}

/// Superposicion sobre la camara en vivo: muestra lo que se va leyendo
/// (nombre, marca, precio) mientras el usuario apunta al producto.
class ArLiveOverlay extends StatelessWidget {
  const ArLiveOverlay({super.key, required this.listenable});

  final ValueNotifier<ProductLabelDetection?> listenable;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ProductLabelDetection?>(
      valueListenable: listenable,
      builder: (context, d, _) {
        if (d == null) return const SizedBox.shrink();
        final name = [
          if ((d.name ?? '').trim().isNotEmpty) d.name!.trim(),
          if ((d.brand ?? '').trim().isNotEmpty) d.brand!.trim(),
        ].join(' · ');
        final price = d.price == null
            ? null
            : '${d.price!.toStringAsFixed(2)} ${d.currency ?? 'CUP'}';
        if (name.isEmpty && price == null && (d.barcode ?? '').isEmpty) {
          return const SizedBox.shrink();
        }
        return Align(
          alignment: const Alignment(0, -0.55),
          child: IgnorePointer(
            child: Container(
              margin: const EdgeInsets.symmetric(horizontal: 28),
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.62),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: Colors.greenAccent, width: 1.4),
              ),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (name.isNotEmpty)
                    Text(
                      name,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 14,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  if (price != null)
                    Text(
                      price,
                      style: const TextStyle(
                        color: Colors.greenAccent,
                        fontSize: 20,
                        fontWeight: FontWeight.w900,
                      ),
                    ),
                  if ((d.barcode ?? '').isNotEmpty)
                    Text(
                      d.barcode!,
                      style: const TextStyle(color: Colors.white70, fontSize: 11),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Panel de resultado: ubica al usuario, busca el producto en la base de datos
/// y en los aportes de la comunidad, y permite aportar si falta.
class CommunityPanel extends StatefulWidget {
  const CommunityPanel({
    super.key,
    required this.detection,
    required this.imagePath,
  });

  final ProductLabelDetection? detection;
  final String? imagePath;

  @override
  State<CommunityPanel> createState() => _CommunityPanelState();
}

class _CommunityPanelState extends State<CommunityPanel> {
  final ApiClient _api = sl<ApiClient>();
  Map<String, dynamic>? _data;
  ({double lat, double lng})? _loc;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    unawaited(_load());
  }

  String get _query {
    final d = widget.detection;
    return [d?.name, d?.brand]
        .where((e) => (e ?? '').trim().isNotEmpty)
        .join(' ')
        .trim();
  }

  Future<void> _load() async {
    final d = widget.detection;
    final barcode = (d?.barcode ?? '').replaceAll(RegExp(r'\D'), '');
    if (_query.isEmpty && barcode.isEmpty) {
      setState(() => _loading = false);
      return;
    }
    _loc = await _currentLocation();
    final res = await _api.get<Map<String, dynamic>>(
      '/comunidad/buscar',
      queryParameters: {
        if (barcode.isNotEmpty) 'barcode': barcode else 'q': _query,
        if (_loc != null) 'lat': _loc!.lat,
        if (_loc != null) 'lng': _loc!.lng,
      },
      parser: (j) => Map<String, dynamic>.from(j as Map),
    );
    if (!mounted) return;
    setState(() {
      _loading = false;
      _data = res.data;
      _error = res.isSuccess ? null : res.error?.message;
    });
  }

  Future<void> _contribute() async {
    final result = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _ContributeSheet(
        detection: widget.detection,
        imagePath: widget.imagePath,
        location: _loc,
      ),
    );
    if (result != null && mounted) {
      final pts = result['puntos_ganados'];
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Gracias por aportar! +$pts puntos'
            '${result['nivel'] != null ? ' · Nivel ${result['nivel']}' : ''}',
          ),
        ),
      );
      setState(() => _loading = true);
      unawaited(_load());
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final here = (_data?['en_establecimiento'] as List?) ?? const [];
    final places = (_data?['en_base_de_datos'] as List?) ?? const [];
    final community = (_data?['comunidad'] as List?) ?? const [];

    Widget header(IconData icon, String text) => Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 6),
      child: Row(
        children: [
          Icon(icon, size: 18, color: theme.colorScheme.primary),
          const SizedBox(width: 6),
          Expanded(
            child: Text(
              text,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w900,
              ),
            ),
          ),
        ],
      ),
    );

    Widget placeTile(Map p) {
      final negocio = p['negocio'] as Map?;
      final price = '${(p['precio'] as num).toStringAsFixed(2)} ${p['moneda']}';
      return Card(
        margin: const EdgeInsets.only(bottom: 6),
        child: ListTile(
          dense: true,
          onTap: () => context.go(AppRoutes.product(p['producto_id'] as String)),
          title: Text(
            negocio?['nombre']?.toString() ?? 'Negocio',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(
            [
              (p['nombre'] ?? '').toString(),
              if (p['distancia_km'] != null) _fmtKm(p['distancia_km'] as num),
            ].join(' · '),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          trailing: Text(
            price,
            style: const TextStyle(fontWeight: FontWeight.w900),
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (_loading)
          const Padding(
            padding: EdgeInsets.all(12),
            child: Center(child: CircularProgressIndicator()),
          )
        else ...[
          if (_error != null)
            Text(_error!, style: TextStyle(color: theme.colorScheme.error)),
          if (here.isNotEmpty) ...[
            header(Icons.place_rounded, 'Estas en un establecimiento: precio aqui'),
            for (final p in here) placeTile(Map.from(p as Map)),
          ],
          if (places.isNotEmpty) ...[
            header(
              Icons.storefront_rounded,
              _loc == null
                  ? 'Donde encontrarlo en la base de datos'
                  : 'Donde encontrarlo (mas cerca primero)',
            ),
            for (final p in places.take(6)) placeTile(Map.from(p as Map)),
          ],
          if (community.isNotEmpty) ...[
            header(Icons.groups_rounded, 'Precios aportados por la comunidad'),
            for (final c in community)
              Card(
                margin: const EdgeInsets.only(bottom: 6),
                child: ListTile(
                  dense: true,
                  title: Text(
                    [c['nombre'], c['marca']]
                        .where((e) => (e ?? '').toString().isNotEmpty)
                        .join(' · '),
                  ),
                  subtitle: Text(
                    '${c['observaciones']} aporte(s)'
                    '${c['precio_min'] != null ? ' · min ${c['precio_min']} / max ${c['precio_max']}' : ''}',
                  ),
                  trailing: c['precio_promedio'] == null
                      ? null
                      : Text(
                          '~${c['precio_promedio']} ${c['moneda']}',
                          style: const TextStyle(fontWeight: FontWeight.w900),
                        ),
                ),
              ),
          ],
          if (_data != null && _data!['encontrado'] != true)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text(
                'Este producto aun no esta en la base de datos. '
                'Ayuda a la comunidad aportandolo con foto y precio.',
                style: theme.textTheme.bodyMedium,
              ),
            ),
          const SizedBox(height: 4),
          FilledButton.tonalIcon(
            onPressed: _contribute,
            icon: const Icon(Icons.add_a_photo_rounded),
            label: const Text('Aportar precio / producto (+puntos)'),
          ),
        ],
      ],
    );
  }
}

class _ContributeSheet extends StatefulWidget {
  const _ContributeSheet({
    required this.detection,
    required this.imagePath,
    required this.location,
  });

  final ProductLabelDetection? detection;
  final String? imagePath;
  final ({double lat, double lng})? location;

  @override
  State<_ContributeSheet> createState() => _ContributeSheetState();
}

class _ContributeSheetState extends State<_ContributeSheet> {
  final ApiClient _api = sl<ApiClient>();
  late final TextEditingController _name;
  late final TextEditingController _brand;
  late final TextEditingController _price;
  late final TextEditingController _place;
  String _currency = 'CUP';
  String? _imagePath;
  bool _sending = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final d = widget.detection;
    _name = TextEditingController(text: d?.name ?? '');
    _brand = TextEditingController(text: d?.brand ?? '');
    _price = TextEditingController(
      text: d?.price == null ? '' : d!.price!.toStringAsFixed(2),
    );
    _place = TextEditingController();
    _currency = (d?.currency ?? 'CUP').toUpperCase();
    if (!const ['CUP', 'MLC', 'USD', 'EUR'].contains(_currency)) {
      _currency = 'CUP';
    }
    _imagePath = widget.imagePath;
  }

  @override
  void dispose() {
    _name.dispose();
    _brand.dispose();
    _price.dispose();
    _place.dispose();
    super.dispose();
  }

  Future<void> _pickPhoto() async {
    final picked = await ImagePicker().pickImage(
      source: ImageSource.camera,
      maxWidth: 1000,
      maxHeight: 1000,
      imageQuality: 70,
    );
    if (picked != null && mounted) setState(() => _imagePath = picked.path);
  }

  Future<void> _send() async {
    final price = double.tryParse(_price.text.trim().replaceAll(',', '.'));
    if (_name.text.trim().length < 2) {
      setState(() => _error = 'Indica el nombre del producto.');
      return;
    }
    if (price == null || price < 0) {
      setState(() => _error = 'Indica un precio valido.');
      return;
    }
    setState(() {
      _sending = true;
      _error = null;
    });
    String? image;
    final path = _imagePath;
    if (path != null && path.isNotEmpty) {
      try {
        final bytes = await XFile(path).readAsBytes();
        if (bytes.length < 2500000) {
          image = 'data:image/jpeg;base64,${base64Encode(bytes)}';
        }
      } on Object {
        image = null;
      }
    }
    final res = await _api.post<Map<String, dynamic>>(
      '/comunidad/aportes',
      data: {
        'nombre': _name.text.trim(),
        'marca': _brand.text.trim(),
        'categoria': widget.detection?.category,
        'codigo_barras': widget.detection?.barcode,
        'precio': price,
        'moneda': _currency,
        'establecimiento': _place.text.trim(),
        if (widget.location != null) 'lat': widget.location!.lat,
        if (widget.location != null) 'lng': widget.location!.lng,
        if (image != null) 'imagen': image,
      },
      parser: (j) => Map<String, dynamic>.from(j as Map),
    );
    if (!mounted) return;
    if (res.isSuccess && res.data != null) {
      Navigator.of(context).pop(res.data);
    } else {
      setState(() {
        _sending = false;
        _error = res.error?.statusCode == 401
            ? 'Inicia sesion para aportar y ganar puntos.'
            : (res.error?.message ?? 'No se pudo enviar el aporte.');
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(
        16,
        0,
        16,
        MediaQuery.of(context).viewInsets.bottom + 16,
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Aportar producto y precio',
              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w900,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              widget.location == null
                  ? 'Sin ubicacion: el aporte no se usara en el analisis por zona.'
                  : 'Se guardara tu ubicacion aproximada para analizar tendencias.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _name,
              decoration: const InputDecoration(
                labelText: 'Producto (ej. Cerveza)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _brand,
              decoration: const InputDecoration(
                labelText: 'Marca / tipo (ej. Bucanero)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _price,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Precio',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                DropdownButton<String>(
                  value: _currency,
                  items: const ['CUP', 'MLC', 'USD', 'EUR']
                      .map((c) => DropdownMenuItem(value: c, child: Text(c)))
                      .toList(),
                  onChanged: (v) => setState(() => _currency = v ?? 'CUP'),
                ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _place,
              decoration: const InputDecoration(
                labelText: 'Establecimiento (opcional)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: _sending ? null : _pickPhoto,
              icon: const Icon(Icons.photo_camera_rounded),
              label: Text(
                _imagePath == null ? 'Tomar foto del producto' : 'Cambiar foto',
              ),
            ),
            if (_error != null) ...[
              const SizedBox(height: 8),
              Text(
                _error!,
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            ],
            const SizedBox(height: 12),
            FilledButton(
              onPressed: _sending ? null : _send,
              child: _sending
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Text('Enviar aporte'),
            ),
          ],
        ),
      ),
    );
  }
}
