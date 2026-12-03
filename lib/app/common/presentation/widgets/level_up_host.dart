import 'dart:async';

import 'package:flutter/material.dart';

import '../../../config/injection/injection.dart';
import '../../services/level_up_service.dart';

/// Envuelve la app y muestra un modal de felicitacion cuando el usuario sube
/// de nivel, con la barra de progreso hacia el siguiente nivel.
class LevelUpHost extends StatefulWidget {
  const LevelUpHost({super.key, required this.child});

  final Widget child;

  @override
  State<LevelUpHost> createState() => _LevelUpHostState();
}

class _LevelUpHostState extends State<LevelUpHost> with WidgetsBindingObserver {
  StreamSubscription<LevelUpEvent>? _subscription;
  LevelUpEvent? _event;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    final service = sl<LevelUpService>();
    _subscription = service.events.listen(_onEvent);
    Future<void>.delayed(const Duration(seconds: 3), service.check);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      sl<LevelUpService>().check();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _subscription?.cancel();
    super.dispose();
  }

  Future<void> _onEvent(LevelUpEvent event) async {
    if (!mounted) return;
    setState(() => _event = event);
  }

  @override
  Widget build(BuildContext context) {
    final event = _event;
    return Stack(
      children: [
        widget.child,
        if (event != null)
          Positioned.fill(
            child: Material(
              color: Colors.black.withValues(alpha: 0.6),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 380),
                  child: _LevelUpDialog(
                    event: event,
                    onClose: () => setState(() => _event = null),
                  ),
                ),
              ),
            ),
          ),
      ],
    );
  }
}

class _LevelUpDialog extends StatelessWidget {
  const _LevelUpDialog({required this.event, required this.onClose});

  final LevelUpEvent event;
  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final overview = event.overview;
    final next = overview.nextLevel;
    final scheme = Theme.of(context).colorScheme;
    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(24)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 28, 24, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.2, end: 1),
              duration: const Duration(milliseconds: 700),
              curve: Curves.elasticOut,
              builder: (context, scale, child) =>
                  Transform.scale(scale: scale, child: child),
              child: Container(
                width: 92,
                height: 92,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: LinearGradient(
                    colors: [Color(0xFFE3AB5B), Color(0xFFB8741A)],
                  ),
                ),
                child: const Icon(
                  Icons.emoji_events_rounded,
                  size: 54,
                  color: Colors.white,
                ),
              ),
            ),
            const SizedBox(height: 18),
            Text(
              '¡Felicidades!',
              style: Theme.of(
                context,
              ).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w900),
            ),
            const SizedBox(height: 6),
            Text(
              'Subiste al nivel ${event.levelKey.toUpperCase()}',
              textAlign: TextAlign.center,
              style: TextStyle(
                color: scheme.secondary,
                fontWeight: FontWeight.w900,
                fontSize: 16,
              ),
            ),
            Text(
              event.levelTitle,
              style: const TextStyle(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 20),
            TweenAnimationBuilder<double>(
              tween: Tween(begin: 0, end: overview.progress),
              duration: const Duration(milliseconds: 1200),
              curve: Curves.easeOutCubic,
              builder: (context, value, _) => ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: LinearProgressIndicator(value: value, minHeight: 12),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              next == null
                  ? '¡Llegaste al nivel más alto!'
                  : 'Te faltan ${overview.pointsToNext} pts para '
                        '${next.key.toUpperCase()} (${next.minimumPoints} pts)',
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 18),
            SizedBox(
              width: double.infinity,
              child: FilledButton(
                onPressed: onClose,
                child: const Text('¡Seguir ganando puntos!'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
