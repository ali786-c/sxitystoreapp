import 'package:flutter/material.dart';

import 'package:cricket_scorer_app/core/theme/pitch_theme.dart';
import 'package:cricket_scorer_app/domain/scoring/scoring.dart';
import 'package:cricket_scorer_app/models/models.dart';
import 'package:cricket_scorer_app/views/widgets/player_picker.dart';

/// Formats the active bowler's live figures as `O-M-R-W`.
String formatBowlerLine(InningsState inn) {
  final f = inn.bowling[inn.currentBowlerId];
  if (f == null) return '';
  return '${oversText(f.legalBalls, inn.ballsPerOver)}-${f.maidens}-${f.runs}-${f.wickets}';
}

/// Shared striker / non-striker row for live scoring cards.
/// Supports tap-to-swap-strike and double-tap-to-replace-batter when live.
class CreasePlayerRow extends StatelessWidget {
  final String playerId;
  final bool isStriker;
  final InningsState inn;
  final String Function(String) nameOf;
  final bool interactive;
  final VoidCallback? onTap;
  final VoidCallback? onDoubleTap;

  const CreasePlayerRow({
    super.key,
    required this.playerId,
    required this.isStriker,
    required this.inn,
    required this.nameOf,
    this.interactive = false,
    this.onTap,
    this.onDoubleTap,
  });

  @override
  Widget build(BuildContext context) {
    final f = inn.batting[playerId];
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          if (isStriker)
            const Padding(
              padding: EdgeInsets.only(right: 6),
              child: Icon(
                Icons.sports_cricket,
                size: 16,
                color: PitchTheme.secondary,
              ),
            ),
          Expanded(
            child: Text(
              nameOf(playerId),
              style: TextStyle(
                fontWeight: isStriker ? FontWeight.w800 : FontWeight.w600,
                color: PitchTheme.onSurface,
                fontSize: 14,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Text(
            '${f?.runs ?? 0}',
            style: const TextStyle(
              fontWeight: FontWeight.w900,
              color: PitchTheme.primary,
              fontSize: 14,
            ),
          ),
          Text(
            ' (${f?.balls ?? 0}b)',
            style: const TextStyle(
              fontWeight: FontWeight.w500,
              color: PitchTheme.outline,
              fontSize: 12,
            ),
          ),
        ],
      ),
    );
    if (!interactive) return row;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      onDoubleTap: onDoubleTap,
      child: row,
    );
  }
}

/// Unified ball input dialog used by both ScoringScreen and SuperOverScreen
/// for Other runs, Wicket, Wide, No Ball, Bye, and Leg Bye.
Future<BallInput?> showBallInputDialog(
  BuildContext context, {
  required InningsState inn,
  required String Function(String) nameOf,
  required String title,
  int initialRuns = 0,
  bool runsEditable = true,
  List<String> wicketTypes = const [],
  String runsLabel = 'Runs',
}) async {
  var runs = initialRuns;
  String? wicketType;
  String? fielder;
  var outIsStriker = true;
  final bowlingXI = inn.bowlingXI;
  return showDialog<BallInput>(
    context: context,
    builder: (c) => StatefulBuilder(
      builder: (c, setD) => AlertDialog(
        title: Text(title, style: const TextStyle(fontWeight: FontWeight.w800)),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (runsEditable)
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    IconButton(
                      onPressed: () =>
                          setD(() => runs = runs > 0 ? runs - 1 : 0),
                      icon: const Icon(Icons.remove_circle_outline),
                    ),
                    Text(
                      '$runs',
                      style: const TextStyle(
                        fontSize: 26,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    IconButton(
                      onPressed: () => setD(() => runs++),
                      icon: const Icon(Icons.add_circle_outline),
                    ),
                    Flexible(
                      child: Text(
                        runsLabel,
                        style: const TextStyle(fontSize: 13),
                      ),
                    ),
                  ],
                ),
              if (wicketTypes.isNotEmpty) ...[
                const Divider(),
                const SizedBox(height: 6),
                DropdownButtonFormField<String?>(
                  initialValue: wicketType,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: 'Wicket (optional)',
                    filled: true,
                    fillColor: PitchTheme.surfaceContainerLow,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: null,
                      child: Text('No wicket'),
                    ),
                    ...wicketTypes.map(
                      (w) => DropdownMenuItem(
                        value: w,
                        child: Text(
                          w,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ),
                  ],
                  onChanged: (v) => setD(() => wicketType = v),
                ),
                if (wicketType != null &&
                    wicketType != 'Bowled' &&
                    wicketType != 'LBW' &&
                    wicketType != 'Hit Wicket' &&
                    wicketType != 'Mankad' &&
                    wicketType != 'Retired Out' &&
                    wicketType != 'Obstructing the Field' &&
                    wicketType != 'Hit the Ball Twice' &&
                    wicketType != 'Timed Out') ...[
                  const SizedBox(height: 12),
                  PlayerDropdownField(
                    label: 'Fielder',
                    playerIds: bowlingXI,
                    value: fielder,
                    nameOf: nameOf,
                    onChanged: (v) => setD(() => fielder = v),
                  ),
                ],
                if (wicketType == 'Run Out' || wicketType == 'Mankad') ...[
                  const SizedBox(height: 12),
                  DropdownButtonFormField<bool>(
                    initialValue: outIsStriker,
                    isExpanded: true,
                    decoration: InputDecoration(
                      labelText: 'Who is out?',
                      filled: true,
                      fillColor: PitchTheme.surfaceContainerLow,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 10,
                      ),
                      border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(10),
                      ),
                    ),
                    items: const [
                      DropdownMenuItem(value: true, child: Text('Striker')),
                      DropdownMenuItem(
                        value: false,
                        child: Text('Non-striker'),
                      ),
                    ],
                    onChanged: (v) => setD(() => outIsStriker = v ?? true),
                  ),
                ],
              ],
            ],
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              const typeMap = {
                'Bowled': 'bowled',
                'Caught': 'caught',
                'LBW': 'lbw',
                'Run Out': 'runOut',
                'Stumped': 'stumped',
                'Hit Wicket': 'hitWicket',
                'Mankad': 'mankad',
                'Retired Out': 'retiredOut',
                'Obstructing the Field': 'obstructing',
                'Hit the Ball Twice': 'hitTwice',
                'Timed Out': 'timedOut',
              };
              Navigator.pop(
                c,
                BallInput(
                  batRuns: runs,
                  isWicket: wicketType != null,
                  wicketType: wicketType == null
                      ? ''
                      : (typeMap[wicketType] ?? ''),
                  fielderId: wicketType == 'Mankad'
                      ? inn.currentBowlerId
                      : (fielder ?? ''),
                  outPlayerId:
                      (wicketType == 'Run Out' || wicketType == 'Mankad')
                      ? (outIsStriker ? inn.strikerId : inn.nonStrikerId)
                      : '',
                ),
              );
            },
            child: const Text('Record ball'),
          ),
        ],
      ),
    ),
  );
}

/// Shared Pitch Dynamic 4-column scoring keypad used by both
/// [ScoringScreen] and [SuperOverScreen].
class ScoringPad extends StatelessWidget {
  final InningsState inn;
  final String Function(String) nameOf;
  final Future<void> Function(BallInput input) onRecord;

  /// Optional shot-plotting callback (used by [ScoringScreen] for wagon wheel;
  /// omitted in [SuperOverScreen] for direct scoring).
  final Future<Offset?> Function(String title)? onPlotShot;

  const ScoringPad({
    super.key,
    required this.inn,
    required this.nameOf,
    required this.onRecord,
    this.onPlotShot,
  });

  @override
  Widget build(BuildContext context) {
    Widget runBtn(String label, int runs) => Expanded(
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: runs == 6
                ? PitchTheme.primary
                : (runs == 4
                      ? PitchTheme.secondary
                      : PitchTheme.surfaceContainerLowest),
            foregroundColor: runs == 6
                ? PitchTheme.tertiaryFixed
                : (runs == 4 ? Colors.white : PitchTheme.onSurface),
            side: (runs < 4)
                ? const BorderSide(color: PitchTheme.outlineVariant, width: 1.2)
                : null,
            elevation: runs >= 4 ? 2 : 1,
            padding: const EdgeInsets.symmetric(vertical: 14),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          onPressed: () async {
            double? sx, sy;
            if (runs > 0 && onPlotShot != null) {
              final p = await onPlotShot!('$label runs — shot plot');
              if (p == null) return;
              if (p != const Offset(0, 0)) {
                sx = p.dx;
                sy = p.dy;
              }
            }
            await onRecord(BallInput(batRuns: runs, shotX: sx, shotY: sy));
          },
          child: Text(
            label,
            style: TextStyle(
              fontSize: 18,
              fontWeight: FontWeight.w900,
              color: runs == 6
                  ? PitchTheme.tertiaryFixed
                  : (runs == 4 ? Colors.white : PitchTheme.onSurface),
            ),
          ),
        ),
      ),
    );

    Widget extraBtn(String label, VoidCallback fn) => Expanded(
      child: Padding(
        padding: const EdgeInsets.all(3),
        child: OutlinedButton(
          style: OutlinedButton.styleFrom(
            backgroundColor: PitchTheme.surfaceContainerLowest,
            foregroundColor: PitchTheme.onSurface,
            side: const BorderSide(color: PitchTheme.outlineVariant, width: 1.2),
            padding: const EdgeInsets.symmetric(vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(10),
            ),
          ),
          onPressed: fn,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13),
          ),
        ),
      ),
    );

    return Column(
      children: [
        const SizedBox(height: 8),
        Row(
          children: [
            runBtn('0', 0),
            runBtn('1', 1),
            runBtn('2', 2),
            runBtn('3', 3),
          ],
        ),
        Row(
          children: [
            runBtn('4', 4),
            runBtn('6', 6),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(3),
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: PitchTheme.surfaceContainerLowest,
                    foregroundColor: PitchTheme.onSurface,
                    side: const BorderSide(
                      color: PitchTheme.outlineVariant,
                      width: 1.2,
                    ),
                    elevation: 1,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: () async {
                    final input = await showBallInputDialog(
                      context,
                      inn: inn,
                      nameOf: nameOf,
                      title: 'Other runs',
                      runsLabel: 'runs',
                    );
                    if (input != null) {
                      await onRecord(BallInput(batRuns: input.batRuns));
                    }
                  },
                  child: const Text(
                    'Other',
                    style: TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w800,
                      color: PitchTheme.onSurface,
                    ),
                  ),
                ),
              ),
            ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.all(3),
                child: FilledButton(
                  style: FilledButton.styleFrom(
                    backgroundColor: PitchTheme.error,
                    foregroundColor: Colors.white,
                    elevation: 2,
                    padding: const EdgeInsets.symmetric(vertical: 14),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(10),
                    ),
                  ),
                  onPressed: () async {
                    final input = await showBallInputDialog(
                      context,
                      inn: inn,
                      nameOf: nameOf,
                      title: inn.isFreeHit ? 'Wicket (Free Hit)' : 'Wicket',
                      runsEditable: true,
                      runsLabel: 'runs completed (run out)',
                      wicketTypes: inn.isFreeHit
                          ? const [
                              'Run Out',
                              'Obstructing the Field',
                              'Hit the Ball Twice',
                            ]
                          : const [
                              'Bowled',
                              'Caught',
                              'LBW',
                              'Run Out',
                              'Stumped',
                              'Hit Wicket',
                              'Mankad',
                              'Retired Out',
                              'Obstructing the Field',
                              'Hit the Ball Twice',
                              'Timed Out',
                            ],
                    );
                    if (input != null && input.isWicket) {
                      if (input.wicketType != 'runOut') input.batRuns = 0;
                      if (onPlotShot != null) {
                        final p = await onPlotShot!('Wicket — shot plot');
                        if (p == null) return;
                        if (p != const Offset(0, 0)) {
                          input.shotX = p.dx;
                          input.shotY = p.dy;
                        }
                      }
                      await onRecord(input);
                    }
                  },
                  child: const Text(
                    'Wicket',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                  ),
                ),
              ),
            ),
          ],
        ),
        Row(
          children: [
            extraBtn('Wide', () async {
              final input = await showBallInputDialog(
                context,
                inn: inn,
                nameOf: nameOf,
                title: 'Wide ball',
                runsLabel: 'extra runs beyond penalty',
                wicketTypes: const ['Stumped', 'Run Out'],
              );
              if (input != null) {
                await onRecord(
                  BallInput(
                    extraType: 'wide',
                    extraRuns: input.batRuns,
                    isWicket: input.isWicket,
                    wicketType: input.wicketType,
                    fielderId: input.fielderId,
                    outPlayerId: input.outPlayerId,
                  ),
                );
              }
            }),
            extraBtn('No Ball', () async {
              final input = await showBallInputDialog(
                context,
                inn: inn,
                nameOf: nameOf,
                title: 'No ball',
                runsLabel: 'runs off the bat',
                wicketTypes: const ['Run Out'],
              );
              if (input != null) {
                await onRecord(
                  BallInput(
                    extraType: 'noBall',
                    batRuns: input.batRuns,
                    extraRuns: input.extraRuns,
                    isWicket: input.isWicket,
                    wicketType: input.wicketType,
                    fielderId: input.fielderId,
                    outPlayerId: input.outPlayerId,
                  ),
                );
              }
            }),
            extraBtn('Bye', () async {
              final input = await showBallInputDialog(
                context,
                inn: inn,
                nameOf: nameOf,
                title: 'Byes',
                initialRuns: 1,
                runsLabel: 'byes',
                wicketTypes: const ['Run Out'],
              );
              if (input != null) {
                await onRecord(
                  BallInput(
                    extraType: 'bye',
                    batRuns: input.batRuns,
                    isWicket: input.isWicket,
                    wicketType: input.wicketType,
                    fielderId: input.fielderId,
                    outPlayerId: input.outPlayerId,
                  ),
                );
              }
            }),
            extraBtn('Leg Bye', () async {
              final input = await showBallInputDialog(
                context,
                inn: inn,
                nameOf: nameOf,
                title: 'Leg byes',
                initialRuns: 1,
                runsLabel: 'leg byes',
                wicketTypes: const ['Run Out'],
              );
              if (input != null) {
                await onRecord(
                  BallInput(
                    extraType: 'legBye',
                    batRuns: input.batRuns,
                    isWicket: input.isWicket,
                    wicketType: input.wicketType,
                    fielderId: input.fielderId,
                    outPlayerId: input.outPlayerId,
                  ),
                );
              }
            }),
          ],
        ),
        const SizedBox(height: 4),
      ],
    );
  }
}
