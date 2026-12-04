import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:share_plus/share_plus.dart';

import '../../../../config/injection/injection.dart';
import '../../../../config/routes/app_routes.dart';
import '../../blocs/gamification/gamification_cubit.dart';
import '../../blocs/gamification/gamification_state.dart';
import '../../data/models/gamification_missions.dart';

const _appShareText =
    'Descubre ConKkao: precios, negocios y ofertas de tu zona. '
    'Entra en https://conkkao-pwa.vercel.app';

class GamificationScreen extends StatelessWidget {
  const GamificationScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (_) => sl<GamificationCubit>()..load(),
      child: const _GamificationView(),
    );
  }
}

class _GamificationView extends StatelessWidget {
  const _GamificationView();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: BlocBuilder<GamificationCubit, GamificationState>(
        builder: (context, state) {
          final overview = state.overview;
          final summary = state.summary;
          return RefreshIndicator(
            onRefresh: () => context.read<GamificationCubit>().load(),
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 28),
              children: [
                Text(
                  'Misiones y nivel',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'Completa misiones, gana puntos y sube de nivel para '
                  'desbloquear publicar en el feed, buscar empleo y más.',
                ),
                const SizedBox(height: 16),
                if (state.status == GamificationStatus.loading &&
                    overview == null)
                  const Center(child: CircularProgressIndicator())
                else if (overview == null)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Text(
                        state.message ?? 'No hay datos de gamificación todavía.',
                      ),
                    ),
                  )
                else ...[
                  _LevelCard(overview: overview),
                  const SizedBox(height: 14),
                  Card(
                    margin: const EdgeInsets.only(bottom: 12),
                    child: ListTile(
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 8,
                      ),
                      leading: _IconBadge(
                        icon: Icons.groups_rounded,
                        color: Theme.of(context).colorScheme.secondary,
                      ),
                      title: const Text('Mis aportes a la comunidad'),
                      subtitle: const Text(
                        'Productos y precios que aportaste, y sus tendencias.',
                      ),
                      trailing: const Icon(Icons.chevron_right_rounded),
                      onTap: () =>
                          context.push(AppRoutes.communityContributions),
                    ),
                  ),
                  const SizedBox(height: 20),
                  _SectionTitle('Desbloqueos'),
                  ...overview.unlockables.map(_UnlockTile.new),
                  const SizedBox(height: 20),
                  _SectionTitle('Misiones'),
                  ...overview.missions.map((m) => _MissionTile(mission: m)),
                  const SizedBox(height: 20),
                  _SectionTitle('Niveles'),
                  _LevelsTable(overview: overview),
                  const SizedBox(height: 20),
                  _SectionTitle('Movimientos recientes'),
                  if (summary == null || summary.recentMovements.isEmpty)
                    const Card(
                      child: Padding(
                        padding: EdgeInsets.all(16),
                        child: Text('Aún no hay movimientos.'),
                      ),
                    )
                  else
                    ...summary.recentMovements.map((movement) {
                      final date = movement.createdAt == null
                          ? 'Sin fecha'
                          : DateFormat(
                              'dd/MM/yyyy HH:mm',
                            ).format(movement.createdAt!.toLocal());
                      final negative = movement.points < 0;
                      return Card(
                        margin: const EdgeInsets.only(bottom: 10),
                        child: ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 14,
                            vertical: 6,
                          ),
                          leading: _IconBadge(
                            icon: negative
                                ? Icons.shopping_bag_outlined
                                : Icons.stars_rounded,
                            color: negative
                                ? Colors.redAccent
                                : Theme.of(context).colorScheme.secondary,
                          ),
                          title: Text(movement.description ?? movement.type),
                          subtitle: Text(date),
                          trailing: Text(
                            negative
                                ? '${movement.points}'
                                : '+${movement.points}',
                            style: TextStyle(
                              fontWeight: FontWeight.w900,
                              color: negative ? Colors.redAccent : null,
                            ),
                          ),
                        ),
                      );
                    }),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

class _SectionTitle extends StatelessWidget {
  const _SectionTitle(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 12),
    child: Text(
      text,
      style: Theme.of(
        context,
      ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w900),
    ),
  );
}

class _LevelCard extends StatelessWidget {
  const _LevelCard({required this.overview});

  final MissionsOverview overview;

  @override
  Widget build(BuildContext context) {
    final next = overview.nextLevel;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    'Nivel ${overview.level.toUpperCase()}',
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.secondary,
                      fontWeight: FontWeight.w900,
                      fontSize: 18,
                    ),
                  ),
                ),
                Text(
                  '${overview.points} pts totales',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: overview.progress,
                minHeight: 12,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              next == null
                  ? 'Ya estás en el nivel más alto.'
                  : 'Te faltan ${overview.pointsToNext} pts para '
                        '${next.key.toUpperCase()} (${next.minimumPoints} pts).',
            ),
            const Divider(height: 28),
            Row(
              children: [
                const Icon(Icons.savings_outlined),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Puntos disponibles para gastar',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                ),
                Text(
                  '${overview.availablePoints}',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w900,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Tu nivel depende de los puntos totales ganados y nunca baja. '
              'Los puntos disponibles se gastan al publicar en el feed.',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _UnlockTile extends StatelessWidget {
  const _UnlockTile(this.item);

  final Unlockable item;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = item.unlocked ? Colors.green : scheme.onSurfaceVariant;
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            _IconBadge(
              icon: item.unlocked
                  ? Icons.lock_open_rounded
                  : Icons.lock_outline_rounded,
              color: color,
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    item.title,
                    style: const TextStyle(
                      fontWeight: FontWeight.w900,
                      fontSize: 15,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    item.description,
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: [
                      _Pill(
                        text: 'Nivel ${item.requiredLevel.toUpperCase()}',
                        color: scheme.secondary,
                      ),
                      if (item.cost > 0)
                        _Pill(
                          text: '${item.cost} pts por uso',
                          color: scheme.tertiary,
                        ),
                      _Pill(
                        text: item.unlocked ? 'Activo' : 'Bloqueado',
                        color: color,
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _IconBadge extends StatelessWidget {
  const _IconBadge({required this.icon, required this.color});

  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    width: 44,
    height: 44,
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.16),
      borderRadius: BorderRadius.circular(14),
    ),
    child: Icon(icon, color: color),
  );
}

class _Pill extends StatelessWidget {
  const _Pill({required this.text, required this.color});

  final String text;
  final Color color;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
    decoration: BoxDecoration(
      color: color.withValues(alpha: 0.14),
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      text,
      style: TextStyle(
        color: color,
        fontSize: 11.5,
        fontWeight: FontWeight.w800,
      ),
    ),
  );
}

class _MissionTile extends StatelessWidget {
  const _MissionTile({required this.mission});

  final Mission mission;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final done = mission.completed;
    final canDo = mission.clientReportable && !done;
    final color = done ? Colors.green : scheme.secondary;
    final progress = mission.limit <= 0
        ? 0.0
        : (mission.done / mission.limit).clamp(0.0, 1.0);
    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: canDo ? () => _run(context) : null,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  _IconBadge(
                    icon: done
                        ? Icons.check_circle_rounded
                        : Icons.flag_outlined,
                    color: color,
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          mission.title,
                          style: const TextStyle(
                            fontWeight: FontWeight.w900,
                            fontSize: 15,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          mission.description,
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  _Pill(text: '+${mission.points} pts', color: color),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Expanded(
                    child: ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: progress,
                        minHeight: 7,
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Text(
                    '${mission.daily ? 'Hoy' : 'Única vez'} · '
                    '${mission.done}/${mission.limit}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
              if (canDo) ...[
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton.tonal(
                    onPressed: () => _run(context),
                    child: const Text('Hacer'),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _run(BuildContext context) async {
    final cubit = context.read<GamificationCubit>();
    final messenger = ScaffoldMessenger.of(context);
    void toast(String? text) {
      if (text != null) {
        messenger.showSnackBar(SnackBar(content: Text(text)));
      }
    }

    switch (mission.key) {
      case 'calificar_apk':
        await showDialog<void>(
          context: context,
          builder: (_) => _RateDialog(cubit: cubit),
        );
      case 'compartir_apk':
        await Share.share(_appShareText);
        toast(await cubit.completeMission('compartir_apk'));
      case 'compartir_enlace_externo':
        toast(
          'Comparte un producto, servicio o negocio desde su pantalla '
          'con el botón de compartir.',
        );
      default:
        toast(await cubit.completeMission(mission.key));
    }
  }
}

class _RateDialog extends StatefulWidget {
  const _RateDialog({required this.cubit});

  final GamificationCubit cubit;

  @override
  State<_RateDialog> createState() => _RateDialogState();
}

class _RateDialogState extends State<_RateDialog> {
  int _stars = 5;
  final _comment = TextEditingController();
  bool _sending = false;
  String? _error;

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    setState(() {
      _sending = true;
      _error = null;
    });
    final error = await widget.cubit.rateApp(
      _stars,
      _comment.text,
      kIsWeb ? 'pwa' : 'apk',
    );
    if (!mounted) return;
    if (error == null) {
      Navigator.of(context).pop();
    } else {
      setState(() {
        _sending = false;
        _error = error;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Califica ConKkao'),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              for (var i = 1; i <= 5; i++)
                IconButton(
                  onPressed: () => setState(() => _stars = i),
                  icon: Icon(
                    i <= _stars ? Icons.star_rounded : Icons.star_border_rounded,
                    color: const Color(0xFFE3AB5B),
                    size: 32,
                  ),
                ),
            ],
          ),
          TextField(
            controller: _comment,
            maxLines: 3,
            maxLength: 500,
            decoration: const InputDecoration(
              hintText: 'Cuéntanos tu experiencia (opcional)',
            ),
          ),
          if (_error != null)
            Text(_error!, style: const TextStyle(color: Colors.redAccent)),
        ],
      ),
      actions: [
        TextButton(
          onPressed: _sending ? null : () => Navigator.of(context).pop(),
          child: const Text('Cancelar'),
        ),
        FilledButton(
          onPressed: _sending ? null : _send,
          child: const Text('Enviar'),
        ),
      ],
    );
  }
}

class _LevelsTable extends StatelessWidget {
  const _LevelsTable({required this.overview});

  final MissionsOverview overview;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Column(
        children: overview.levels.map((level) {
          final current = level.key == overview.level;
          return ListTile(
            dense: true,
            leading: Icon(
              current ? Icons.emoji_events_rounded : Icons.circle_outlined,
              color: current ? const Color(0xFFE3AB5B) : null,
            ),
            title: Text(
              '${level.key.toUpperCase()} · ${level.title}',
              style: TextStyle(
                fontWeight: current ? FontWeight.w900 : FontWeight.w600,
              ),
            ),
            subtitle: level.description == null
                ? null
                : Text(level.description!),
            trailing: Text('${level.minimumPoints} pts'),
          );
        }).toList(),
      ),
    );
  }
}
