import 'package:flutter/material.dart';

import '../../../core/models/nogm/nogm_models.dart';
import '../../../core/repositories/nogm_repository.dart';

/// Builds [builder] only while a «نجم الميلاد» season is active and inside
/// its date window; otherwise takes no space, so the home screen is unchanged
/// outside the season.
class NogmSeasonGate extends StatefulWidget {
  final Widget Function(NogmSeason season) builder;
  final NogmRepository? repository;
  final DateTime Function()? now;

  const NogmSeasonGate({
    super.key,
    required this.builder,
    this.repository,
    this.now,
  });

  @override
  State<NogmSeasonGate> createState() => _NogmSeasonGateState();
}

class _NogmSeasonGateState extends State<NogmSeasonGate> {
  late final Stream<NogmSeason?> _stream =
      (widget.repository ?? NogmRepository()).watchActiveSeason();

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<NogmSeason?>(
      stream: _stream,
      builder: (context, snap) {
        final s = snap.data;
        final now = (widget.now ?? DateTime.now)();
        if (s == null || !s.isRunning(now)) return const SizedBox.shrink();
        return widget.builder(s);
      },
    );
  }
}
