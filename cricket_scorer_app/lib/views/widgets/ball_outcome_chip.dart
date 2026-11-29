import 'package:flutter/material.dart';

import 'package:cricket_scorer_app/core/theme/pitch_theme.dart';
import 'package:cricket_scorer_app/models/models.dart';

/// Shared Pitch Dynamic badge representing a single delivery outcome
/// (wicket in red, boundary 4/6 in emerald, other deliveries in neutral pill).
class BallOutcomeChip extends StatelessWidget {
  final BallEvent event;
  final bool compact;

  const BallOutcomeChip({
    super.key,
    required this.event,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final isBoundary = event.batRuns >= 4 && event.extraType == 'none';
    final isHighlighted = event.isWicket || isBoundary;
    return Container(
      margin: EdgeInsets.only(right: compact ? 0 : 4),
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6 : 7,
        vertical: compact ? 2 : 3,
      ),
      decoration: BoxDecoration(
        color: event.isWicket
            ? PitchTheme.error
            : (isBoundary
                  ? PitchTheme.secondary
                  : PitchTheme.surfaceContainerLow),
        borderRadius: BorderRadius.circular(compact ? 6 : 8),
      ),
      child: Text(
        event.display,
        style: TextStyle(
          fontSize: compact ? 11 : 12,
          fontWeight: FontWeight.w800,
          color: isHighlighted ? Colors.white : PitchTheme.onSurface,
        ),
      ),
    );
  }
}

/// Renders a "This over:" label followed by [BallOutcomeChip]s.
/// Supports wrapping (for scoring screens) or horizontal bouncing scroll
/// (for compact summary cards).
class ThisOverStrip extends StatelessWidget {
  final List<BallEvent> events;
  final String label;
  final bool compact;
  final bool horizontalScroll;

  const ThisOverStrip({
    super.key,
    required this.events,
    this.label = 'This over: ',
    this.compact = false,
    this.horizontalScroll = false,
  });

  @override
  Widget build(BuildContext context) {
    final labelStyle = TextStyle(
      color: PitchTheme.outline,
      fontWeight: compact ? FontWeight.w600 : FontWeight.w700,
      fontSize: compact ? 11 : 12,
    );

    if (horizontalScroll) {
      return SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        physics: const BouncingScrollPhysics(),
        child: Row(
          children: [
            if (label.isNotEmpty) Text(label, style: labelStyle),
            for (var i = 0; i < events.length; i++) ...[
              if (compact && i > 0) const SizedBox(width: 4),
              BallOutcomeChip(event: events[i], compact: compact),
            ],
          ],
        ),
      );
    }

    return Wrap(
      spacing: compact ? 4 : 0,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        if (label.isNotEmpty) Text(label, style: labelStyle),
        for (final e in events) BallOutcomeChip(event: e, compact: compact),
      ],
    );
  }
}
