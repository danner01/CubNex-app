import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../config/http/api_client.dart';
import '../../../business/data/models/product_label_detection.dart';
import '../../../business/data/services/local_product_ocr_service.dart';
import 'scanner_state.dart';
import '../../data/services/local_catalog_service.dart';
import '../../../../common/services/offline_sync_service.dart';

class ScannerCubit extends Cubit<ScannerState> {
  ScannerCubit({
    required ApiClient apiClient,
    LocalCatalogService? catalog,
  }) : _apiClient = apiClient,
       _catalog = catalog ?? LocalCatalogService(),
       super(const ScannerState()) {
    // Mantiene el catalogo local al dia para poder identificar sin conexion.
    unawaited(_catalog.syncIfStale(_apiClient));
  }

  final ApiClient _apiClient;
  final LocalCatalogService _catalog;
  bool _processing = false;

  Future<void> processCode(String rawValue, {String? evento}) async {
    final code = rawValue.trim();
    if (code.isEmpty || _processing) return;

    _processing = true;
    emit(
      state.copyWith(
        status: ScannerStatus.resolving,
        code: code,
        orderQrValidated: false,
        walletQrDetected: false,
        clearOrderResult: true,
        clearProductResult: true,
      ),
    );
    unawaited(_saveScan(code));

        final walletParts = _extractWalletQr(code);
        if (walletParts != null) {
      emit(
        state.copyWith(
              status: ScannerStatus.success,
              orderQrValidated: false,
              walletQrDetected: true,
              walletUserId: walletParts.userId,
              walletAlias: walletParts.alias,
              walletQrPayload: code,
              message: 'QR de billetera detectado.',
            ),
          );
          _processing = false;
          return;
        }

        final orderQrToken = _extractOrderQrToken(code);
        if (orderQrToken == null) {
          emit(
            state.copyWith(
              status: ScannerStatus.failure,
              message:
                  'QR no valido. Escanea un QR de pedido o de billetera ConKkao.',
              orderQrValidated: false,
              walletQrDetected: false,
              clearOrderResult: true,
            ),
          );
          _processing = false;
          return;
        }

        await _validateOrderQr(orderQrToken, code, evento);
        _processing = false;
      }

      ({String? userId, String? alias})? _extractWalletQr(String code) {
        final trimmed = code.trim();
        final lower = trimmed.toLowerCase();
        final looksWallet = lower.startsWith('conkkao://wallet') ||
            lower.contains('wallet/pay') ||
            (lower.contains('uid=') && lower.contains('alias='));
        if (!looksWallet) return null;

        final uri = Uri.tryParse(trimmed);
        if (uri != null) {
          final userId = uri.queryParameters['uid'] ??
              uri.queryParameters['user_id'] ??
              uri.queryParameters['usuario_id'];
          final alias = uri.queryParameters['alias'] ??
              uri.queryParameters['email'] ??
              uri.queryParameters['telefono'];
          if ((userId != null && userId.isNotEmpty) ||
              (alias != null && alias.isNotEmpty)) {
            return (userId: userId, alias: alias);
          }
        }

        final uidMatch = RegExp(
          r'(?:uid|user_id|usuario_id)=([0-9a-fA-F-]{36})',
          caseSensitive: false,
        ).firstMatch(trimmed);
        final aliasMatch = RegExp(
          r'(?:alias|email|telefono)=([^&\s]+)',
          caseSensitive: false,
        ).firstMatch(trimmed);
        if (uidMatch == null && aliasMatch == null) return null;
        return (
          userId: uidMatch?.group(1),
          alias: aliasMatch != null
              ? Uri.decodeComponent(aliasMatch.group(1)!)
              : null,
        );
      }

  Future<void> _validateOrderQr(
    String token,
    String rawCode,
    String? evento,
  ) async {
    final result = await _apiClient.post<Map<String, dynamic>>(
      '/ordenes/validar-qr',
      data: {
        'token': token,
        if (evento != null && evento.isNotEmpty) 'evento': evento,
      },
      parser: (json) {
        if (json is Map) {
          return Map<String, dynamic>.from(json);
        }
        return <String, dynamic>{};
      },
      timeout: const Duration(seconds: 8),
    );

    if (!result.isSuccess) {
      if (isNetworkFailure(result.error) &&
          await _validateOrderQrOffline(token, rawCode, evento)) {
        return;
      }
      final serverMessage =
          result.error?.message ?? 'No se pudo validar el QR de la orden.';
      final normalized = serverMessage.toLowerCase();
      final message =
          normalized.contains('no puede cambiar el estado para tu rol')
          ? '$serverMessage Verifica que el QR se escanee por el rol correcto en esta etapa.'
          : serverMessage;
      emit(
        state.copyWith(
          status: ScannerStatus.failure,
          message: message,
          orderQrValidated: false,
          rawCodeFallback: rawCode,
          clearOrderResult: true,
        ),
      );
      return;
    }

    final payload = result.data ?? const <String, dynamic>{};
    final nextStatus = payload['estado_nuevo']?.toString();
    final previousStatus = payload['estado_anterior']?.toString();
    final order = payload['orden'];
    final orderId = order is Map ? order['id']?.toString() : null;

    final statusMessage =
        nextStatus == null || nextStatus.isEmpty
        ? 'QR validado correctamente.'
        : previousStatus == null || previousStatus.isEmpty
        ? 'Pedido actualizado a: $nextStatus.'
        : 'Pedido actualizado: $previousStatus -> $nextStatus.';

    emit(
      state.copyWith(
        status: ScannerStatus.success,
        orderQrValidated: true,
        orderId: orderId,
        previousStatus: previousStatus,
        nextStatus: nextStatus,
        message:
            orderId == null || orderId.isEmpty
            ? statusMessage
            : '$statusMessage Orden: ${orderId.substring(0, math.min(8, orderId.length))}',
      ),
    );
  }

  /// Sin conexion: el negocio cambia el estado del pedido en este dispositivo
  /// (si el pedido esta en su cache) y se envia al servidor al volver la red.
  Future<bool> _validateOrderQrOffline(
    String token,
    String rawCode,
    String? evento,
  ) async {
    final sync = OfflineSyncService.instance;
    final order = await sync.findOrderByQrToken(token);
    if (order == null || order['_biz_owner'] != true) return false;

    final orderId = order['id'].toString();
    final overrides = await sync.overrides();
    final current = overrides[orderId] ?? (order['estado'] ?? 'nuevo').toString();
    final isDelivery =
        order['solicita_delivery'] == true || current.contains('delivery');

    String? next;
    if (evento != null && evento.trim().isNotEmpty) {
      const allowed = {
        'confirmado_negocio',
        'preparando',
        'listo_para_recoger',
        'vendido_en_tienda',
        'completado',
        'cancelado',
      };
      if (allowed.contains(evento.trim())) next = evento.trim();
    } else if (!isDelivery &&
        const {
          'reservado_recogida',
          'confirmado_negocio',
          'preparando',
          'listo_para_recoger',
        }.contains(current)) {
      next = 'completado';
    } else if (isDelivery &&
        const {'recibido_cliente', 'entregado_por_delivery'}.contains(current)) {
      next = 'completado';
    }

    if (next == null) {
      emit(
        state.copyWith(
          status: ScannerStatus.failure,
          message:
              'Sin conexion: este pedido esta en "$current" y no puede cambiar con este QR.',
          orderQrValidated: false,
          clearOrderResult: true,
        ),
      );
      return true;
    }

    await sync.setOverride(orderId, next);
    await sync.enqueue(
      PendingOp(
        id: sync.newId(),
        kind: 'order_qr',
        method: 'POST',
        path: '/ordenes/validar-qr',
        body: {
          'token': token,
          if (evento != null && evento.isNotEmpty) 'evento': evento,
        },
        createdAt: DateTime.now(),
        orderId: orderId,
      ),
    );
    emit(
      state.copyWith(
        status: ScannerStatus.success,
        orderQrValidated: true,
        orderId: orderId,
        previousStatus: current,
        nextStatus: next,
        message:
            'Sin conexion: pedido actualizado $current -> $next en este dispositivo. Se sincronizara al volver internet.',
      ),
    );
    return true;
  }

  String? _extractOrderQrToken(String code) {
    final trimmed = code.trim();
    if (trimmed.isEmpty) return null;

    final directToken = RegExp(r'(qrt_[A-Za-z0-9_-]+)', caseSensitive: false)
        .firstMatch(trimmed)
        ?.group(1);
    if (directToken != null && directToken.isNotEmpty) {
      return directToken;
    }

    final uri = Uri.tryParse(trimmed);
    if (uri == null) return null;

    for (var index = 0; index < uri.pathSegments.length - 2; index++) {
      if (uri.pathSegments[index].toLowerCase() == 'ordenes' &&
          uri.pathSegments[index + 1].toLowerCase() == 'qr') {
        final token = uri.pathSegments[index + 2].trim();
        if (token.isNotEmpty) return token;
      }
    }

    final queryToken =
        uri.queryParameters['token'] ??
        uri.queryParameters['qr'] ??
        uri.queryParameters['qr_codigo'];
    if (queryToken != null && queryToken.trim().isNotEmpty) {
      return queryToken.trim();
    }

    return null;
  }

  void useRawCode() {
    final code = state.code;
    if (code == null) return;
    emit(
      state.copyWith(
        status: ScannerStatus.success,
        message: 'Código escaneado: $code',
        clearRawCodeFallback: true,
      ),
    );
    _processing = false;
  }

  /// Un codigo de barras detectado en vivo (modo producto) sin fotograma
  /// disponible: deja el codigo listo para buscar en la base de datos.
  Future<void> processProductBarcode(String barcode) async {
    final code = barcode.trim();
    if (code.isEmpty || _processing) return;

    _processing = true;
    emit(
      state.copyWith(
        status: ScannerStatus.resolving,
        orderQrValidated: false,
        walletQrDetected: false,
        clearOrderResult: true,
        clearRawCodeFallback: true,
        clearProductResult: true,
        productDetectedLocally: false,
        message: 'Codigo detectado. Preparando busqueda...',
      ),
    );
    unawaited(_saveScan(code));
    _processing = false;
    final detection = ProductLabelDetection(barcode: code);
    final matches = await _catalog.match(detection);
    emit(
      state.copyWith(
        status: ScannerStatus.success,
        productDetection: detection,
        productQuery: matches.isNotEmpty ? matches.first.entry.name : code,
        catalogMatches: matches,
        message: matches.isNotEmpty
            ? 'Producto encontrado en el catalogo.'
            : 'Codigo de barras detectado. Revisa y busca.',
      ),
    );
  }

  void restart() {
    _processing = false;
    emit(const ScannerState());
  }

  /// Ultima lectura parcial de la camara en vivo (para la superposicion AR).
  final ValueNotifier<ProductLabelDetection?> liveDetection =
      ValueNotifier<ProductLabelDetection?>(null);

  @override
  Future<void> close() {
    liveDetection.dispose();
    return super.close();
  }

  /// Prueba silenciosa de un fotograma de la camara en vivo: solo OCR local.
  /// Devuelve true (y completa el reconocimiento) si ve una etiqueta solida;
  /// si no, no cambia el estado para seguir escaneando.
  Future<bool> probeProductFrame({
    required String imagePath,
    List<int>? imageBytes,
  }) async {
    if (_processing) return false;
    try {
      final detection = await const LocalProductOcrService().detectPackage(
        frontImagePath: imagePath,
      );
      if (detection == null) {
        liveDetection.value = null;
        return false;
      }
      final hasName = detection.name?.trim().isNotEmpty == true;
      final hasBrand = detection.brand?.trim().isNotEmpty == true;
      final hasBarcode = detection.barcode?.trim().isNotEmpty == true;
      liveDetection.value = (hasName || hasBarcode || detection.price != null)
          ? detection
          : null;
      var solid = (hasName && hasBrand) || hasBarcode;
      if (!solid && hasName) {
        final matches = await _catalog.match(detection);
        solid = matches.isNotEmpty && matches.first.score >= 0.6;
      }
      if (!solid) return false;
    } catch (_) {
      return false;
    }
    await detectProductImage(imagePath: imagePath, imageBytes: imageBytes);
    return true;
  }

  /// Escanea un producto capturado con la camara:
  /// reconoce tipo/marca/categoria (OCR local + IA del backend)
  /// y prepara la consulta para buscar en la base de datos.
  Future<void> detectProductImage({
    required String? imagePath,
    List<int>? imageBytes,
  }) async {
    if (_processing || (imagePath == null && imageBytes == null)) return;

    _processing = true;
    emit(
      state.copyWith(
        status: ScannerStatus.resolving,
        orderQrValidated: false,
        walletQrDetected: false,
        clearOrderResult: true,
        clearRawCodeFallback: true,
        clearProductResult: true,
        productImagePath: imagePath,
        productDetectedLocally: false,
        productQuery: null,
        productDetection: null,
        message: 'Reconociendo producto...',
      ),
    );

    ProductLabelDetection? detection;
    var detectedLocally = false;
    var matches = const <CatalogMatch>[];
    const solidScore = 0.6;

    try {
      if (imagePath != null && imagePath.trim().isNotEmpty) {
        detection = await const LocalProductOcrService().detectPackage(
          frontImagePath: imagePath,
        );
        if (detection != null) {
          matches = await _catalog.match(detection);
        }
        final solidName = detection?.name?.trim().isNotEmpty == true;
        final solidBrand = detection?.brand?.trim().isNotEmpty == true;
        detectedLocally =
            (solidName && solidBrand) ||
            (matches.isNotEmpty && matches.first.score >= solidScore);
      }

      final solidMatch = matches.isNotEmpty && matches.first.score >= solidScore;
      if (!solidMatch && imageBytes != null) {
        final base64 = base64Encode(imageBytes);
        final result = await _apiClient.post<ProductLabelDetection>(
          '/vision-ia/detectar-etiqueta',
          data: {
            'imagen_frente_base64': base64,
            'guardar_imagenes': false,
          },
          parser: (json) => json is Map
              ? ProductLabelDetection.fromJson(Map<String, dynamic>.from(json))
              : const ProductLabelDetection(),
          timeout: const Duration(seconds: 15),
        );
        if (result.isSuccess) {
          final ai = result.data;
          if (ai != null) {
            final merged = ProductLabelDetection(
              name: ai.name ?? detection?.name,
              brand: ai.brand ?? detection?.brand,
              barcode: ai.barcode ?? detection?.barcode,
              category: ai.category ?? detection?.category,
              size: ai.size ?? detection?.size,
              price: ai.price,
              currency: ai.currency,
              description: ai.description,
              properties: {
                ...?detection?.properties,
                ...ai.properties,
              },
              confidence: ai.confidence,
            );
            detection = merged;
            matches = await _catalog.match(merged);
          }
        }
      }
    } finally {
      _processing = false;
    }

    if (detection == null) {
      emit(
        state.copyWith(
          status: ScannerStatus.failure,
          productDetection: null,
          productQuery: null,
          productImagePath: imagePath ?? state.productImagePath,
          message:
              'No pudimos reconocer el producto. Apunta mejor a la etiqueta y escanea de nuevo, o busca por texto.',
        ),
      );
      return;
    }

    final query = _buildProductQuery(detection);
    if (query.isEmpty && matches.isEmpty) {
      emit(
        state.copyWith(
          status: ScannerStatus.failure,
          productDetection: detection,
          productQuery: detection.barcode?.trim(),
          productImagePath: imagePath ?? state.productImagePath,
          message:
              'No detectamos nombre ni marca. Revisa el dato detectado o escanea de nuevo.',
        ),
      );
      return;
    }

    emit(
      state.copyWith(
        status: ScannerStatus.success,
        productDetection: detection,
        productQuery: query.isNotEmpty ? query : matches.first.entry.name,
        catalogMatches: matches,
        message: matches.isNotEmpty
            ? 'Encontramos coincidencias en el catalogo.'
            : detectedLocally
            ? 'Producto reconocido localmente.'
            : 'Producto reconocido con IA.',
      ),
    );
  }

  static String _buildProductQuery(ProductLabelDetection detection) {
    final parts = <String>[];
    final name = detection.name?.trim() ?? '';
    final brand = detection.brand?.trim() ?? '';
    final category = detection.category?.trim() ?? '';
    if (name.isNotEmpty) parts.add(name);
    if (brand.isNotEmpty && !parts.contains(brand)) parts.add(brand);
    if (category.isNotEmpty && !parts.contains(category)) parts.add(category);
    return parts.join(' ').trim();
  }

  Future<void> _saveScan(String code) async {
    await _apiClient.post<void>(
      '/historial/escaneos',
      data: {'tipo': _scanType(code), 'contenido': code},
      parser: (_) {},
    );
  }

  String _scanType(String code) {
    final lower = code.toLowerCase();
      if (lower.startsWith('conkkao://wallet') || lower.contains('wallet/pay')) {
        return 'qr_billetera';
      }
      if (lower.contains('qr') || lower.startsWith('http')) return 'qr_producto';
      return 'codigo_barras';
    }
}
