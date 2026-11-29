// Super Over screen (Feature 5): compact ball-by-ball scoring for
// ONE super-over innings at a time. Super-over innings live in
// Match.superOverInnings (outside Match.innings), scored with the
// same applyBall / undoLastBall engine as the main match, so the
// main scorecard, NRR and career stats are never touched by them.
//
// Known simplification (documented in scoring.dart): a batsman
// dismissed in super-over round 1 is not barred from round 2 —
// every round starts from the full match XI with fresh figures.
import 'dart:async';

import 'package:flutter/material.dart';

import 'package:cricket_scorer_app/core/theme/pitch_theme.dart';
import 'package:cricket_scorer_app/core/utils/debug_info.dart';
import 'package:cricket_scorer_app/domain/scoring/scoring.dart';
import 'package:cricket_scorer_app/domain/tournament/tournament_engine.dart';
import 'package:cricket_scorer_app/models/models.dart';
import 'package:cricket_scorer_app/services/auth/auth_service.dart';
import 'package:cricket_scorer_app/services/storage/store.dart';
import 'package:cricket_scorer_app/services/sync/live_match_telemetry_hub.dart';
import 'package:cricket_scorer_app/services/sync/sync_service.dart';
import 'package:cricket_scorer_app/views/widgets/ball_outcome_chip.dart';
import 'package:cricket_scorer_app/views/widgets/player_picker.dart';
import 'package:cricket_scorer_app/views/widgets/scoring_controls.dart';

class SuperOverScreen extends StatefulWidget {
  final Store store;
  final Match match;
  const SuperOverScreen({super.key, required this.store, required this.match});

  @override
  State<SuperOverScreen> createState() => _SuperOverScreenState();
}

class _SuperOverScreenState extends State<SuperOverScreen> {
  Store get store => widget.store;
  Match get match => widget.match;

  /// Index (into match.superOverInnings) of the innings on screen —
  /// always the latest one; starting a chase / a new round appends
  /// the next innings and moves to it.
  int _current = 0;

  bool get _canScore =>
      !store.isRemotePreview &&
      !AuthService().isRestrictedGuest &&
      (match.canUserScore(store.effectiveUserId,
              userCode: store.effectiveUserCode) ||
          (match.tournamentId != null &&
              store.isTournamentOwner(match.tournamentId!)));

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_canScore && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text(
              'Unauthorized: Only the match creator or tournament organizer can score the Super Over.',
            ),
            backgroundColor: PitchTheme.primary,
          ),
        );
        Navigator.pop(context);
      }
    });

    SyncService().scoringActive = true;
    if (match.superOverInnings.isEmpty) {
      startSuperOverInnings(match, 1);
    }
    _current = match.superOverInnings.length - 1;
  }

  @override
  void dispose() {
    if (SyncService().scoringActive) {
      SyncService().scoringActive = false;
      unawaited(SyncService().syncAfterScoring(store));
    }
    super.dispose();
  }

  InningsState get inn => match.superOverInnings[_current];
  int get roundNo => _current ~/ 2 + 1;
  bool get isFirstOfRound => _current % 2 == 0;

  String nameOf(String id) => store.playerName(id);

  Future<void> _afterChange() async {
    if (!_canScore) {
      _snack(
        'Unauthorized: Only the match creator or tournament organizer can score.',
      );
      return;
    }
    try {
      computeResult(match, store.teamName);
      final saved = await store.persistMatchesOnly();
      if (!saved) {
        DebugInfo.record('Ball save failed', StackTrace.current);
        _snack('Ball could not be saved — try again.');
      }
      unawaited(LiveMatchTelemetryHub.instance.onMatchScored(match));
      final tid = match.tournamentId;
      if (tid != null && superOverWinnerId(match) != null) {
        try {
          await applyPlayoffUpdate(store, tid);
        } catch (_) {}
      }
    } catch (e, st) {
      DebugInfo.record(e, st);
      debugPrint('SuperOver _afterChange failed: $e');
      _snack('Scoring update failed — try again.');
    }
    if (mounted) setState(() {});
  }

  void _snack(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
  }

  Future<void> _chooseOpeners() async {
    final battingXI = inn.battingXI;
    final bowlingXI = inn.bowlingXI;
    String? striker = battingXI.isNotEmpty ? battingXI[0] : null;
    String? nonStriker = battingXI.length > 1 ? battingXI[1] : null;
    String? bowler = bowlingXI.isNotEmpty ? bowlingXI[0] : null;
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => StatefulBuilder(
        builder: (c, setD) {
          final sameBatter =
              striker != null && nonStriker != null && striker == nonStriker;
          final canStart =
              striker != null &&
              nonStriker != null &&
              bowler != null &&
              !sameBatter;
          return AlertDialog(
            title: const Text(
              'Openers & Bowler',
              style: TextStyle(fontWeight: FontWeight.w800),
            ),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  PlayerDropdownField(
                    label: 'Striker',
                    playerIds: battingXI,
                    value: striker,
                    nameOf: nameOf,
                    onChanged: (v) => setD(() => striker = v),
                  ),
                  const SizedBox(height: 14),
                  PlayerDropdownField(
                    label: 'Non-striker',
                    playerIds: battingXI,
                    value: nonStriker,
                    nameOf: nameOf,
                    onChanged: (v) => setD(() => nonStriker = v),
                  ),
                  const SizedBox(height: 14),
                  PlayerDropdownField(
                    label: 'Bowler',
                    playerIds: bowlingXI,
                    value: bowler,
                    nameOf: nameOf,
                    icon: Icons.sports_baseball_outlined,
                    onChanged: (v) => setD(() => bowler = v),
                  ),
                  if (sameBatter) ...[
                    const SizedBox(height: 10),
                    const Text(
                      'Striker and non-striker must be different players.',
                      style: TextStyle(
                        color: PitchTheme.error,
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(c, false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: canStart ? () => Navigator.pop(c, true) : null,
                child: const Text('Start'),
              ),
            ],
          );
        },
      ),
    );
    if (ok == true && striker != null && nonStriker != null && bowler != null) {
      if (striker == nonStriker) {
        _snack('Striker and non-striker must be different');
        return;
      }
      setOpeners(inn, striker!, nonStriker!, bowler!);
      await _afterChange();
    }
  }

  Future<void> _chooseNextBatter() async {
    final atCrease = {inn.strikerId, inn.nonStrikerId}..remove('');
    final out =
        inn.batting.entries.where((e) => e.value.out).map((e) => e.key).toSet();
    final available = inn.battingXI
        .where((id) => !atCrease.contains(id) && !out.contains(id))
        .toList();
    final picked = await showPlayerPickerDialog(
      context,
      title: 'Next batter',
      playerIds: available,
      nameOf: nameOf,
    );
    if (picked != null) {
      setNextBatter(inn, picked);
      await _afterChange();
    }
  }

  Future<void> _chooseBowler() async {
    final available =
        inn.bowlingXI.where((id) => id != inn.lastBowlerId).toList();
    final picked = await showPlayerPickerDialog(
      context,
      title: 'Bowler',
      playerIds: available,
      nameOf: nameOf,
    );
    if (picked != null) {
      if (!setBowler(inn, picked)) {
        _snack('That bowler bowled the previous over');
        return;
      }
      await _afterChange();
    }
  }

  Future<void> _replaceBatsman(String outId) async {
    final candidates = replaceBatsmanCandidates(inn, outId);
    if (candidates.isEmpty) {
      _snack('No other batter available to replace ${nameOf(outId)}');
      return;
    }
    final picked = await showPlayerPickerDialog(
      context,
      title: 'Replace ${nameOf(outId)} with',
      playerIds: candidates,
      nameOf: nameOf,
    );
    if (picked != null && replaceBatsman(inn, outId, picked)) {
      await _afterChange();
    }
  }

  Future<void> _record(BallInput input) async {
    if (!applyBall(inn, input)) {
      _snack('Ball could not be recorded');
      return;
    }
    await _afterChange();
  }

  Future<void> _startNextInnings() async {
    final next = startSuperOverInnings(match, match.superOverInnings.length + 1);
    _current = match.superOverInnings.indexOf(next);
    await _afterChange();
  }

  @override
  Widget build(BuildContext context) {
    final inn = this.inn;
    final battingName = store.teamName(inn.battingTeamId);
    final needsOpeners =
        inn.events.isEmpty && inn.strikerId == '' && !inn.isComplete;
    final target = inn.target;
    final needRuns = target > 0 ? target - inn.totalRuns : 0;
    final ballsLeft = inn.oversLimit * inn.ballsPerOver - inn.legalBalls;
    final crr = inn.legalBalls == 0
        ? 0.0
        : inn.totalRuns * inn.ballsPerOver / inn.legalBalls;

    return Scaffold(
      backgroundColor: PitchTheme.surface,
      appBar: AppBar(
        backgroundColor: PitchTheme.surface,
        surfaceTintColor: Colors.transparent,
        title: Text(
          'Super Over — Round $roundNo',
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            color: PitchTheme.onSurface,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.undo),
            tooltip: 'Undo last ball',
            onPressed: inn.events.isEmpty && inn.undoStack.isEmpty
                ? null
                : () async {
                    if (inn.undoStack.isEmpty) {
                      _snack('Undo is not available for this ball.');
                      return;
                    }
                    if (undoLastBall(inn)) await _afterChange();
                  },
          ),
        ],
      ),
      body: ListView(
        physics: const BouncingScrollPhysics(),
        padding: const EdgeInsets.all(14),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: PitchTheme.cardDecoration(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Super Over • Round $roundNo • '
                  'Innings ${isFirstOfRound ? 1 : 2} of the round',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: PitchTheme.outline,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  '$battingName — Super Over',
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w800,
                    color: PitchTheme.onSurface,
                  ),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Flexible(
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Text(
                            '${inn.totalRuns}/${inn.wickets}',
                            style: const TextStyle(
                              fontSize: 26,
                              fontWeight: FontWeight.w900,
                              color: PitchTheme.primary,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              '(${oversText(inn.legalBalls, inn.ballsPerOver)} ov)',
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: PitchTheme.outline,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: PitchTheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        'CRR ${crr.toStringAsFixed(2)}',
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: PitchTheme.secondary,
                        ),
                      ),
                    ),
                    if (inn.isFreeHit) ...[
                      const SizedBox(width: 6),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: PitchTheme.tertiaryFixed,
                          borderRadius: BorderRadius.circular(8),
                          boxShadow: [
                            BoxShadow(
                              color: PitchTheme.tertiaryFixed.withValues(
                                alpha: 0.4,
                              ),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: const Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.bolt,
                              size: 13,
                              color: PitchTheme.primary,
                            ),
                            SizedBox(width: 2),
                            Text(
                              'FREE HIT',
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w900,
                                color: PitchTheme.primary,
                                letterSpacing: 0.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
                if (target > 0) ...[
                  const SizedBox(height: 8),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: PitchTheme.secondaryContainer.withValues(alpha: 0.35),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      'Target $target • Need $needRuns off $ballsLeft balls',
                      style: const TextStyle(
                        color: PitchTheme.onSecondaryContainer,
                        fontWeight: FontWeight.w800,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
                const Divider(height: 20, color: PitchTheme.surfaceContainerLow),
                if (inn.strikerId.isNotEmpty)
                  CreasePlayerRow(
                    playerId: inn.strikerId,
                    isStriker: true,
                    inn: inn,
                    nameOf: nameOf,
                    interactive: !inn.isComplete,
                    onTap: () async {
                      if (setStrikeTo(inn, inn.strikerId)) await _afterChange();
                    },
                    onDoubleTap: () => _replaceBatsman(inn.strikerId),
                  ),
                if (inn.nonStrikerId.isNotEmpty)
                  CreasePlayerRow(
                    playerId: inn.nonStrikerId,
                    isStriker: false,
                    inn: inn,
                    nameOf: nameOf,
                    interactive: !inn.isComplete,
                    onTap: () async {
                      if (setStrikeTo(inn, inn.nonStrikerId)) {
                        await _afterChange();
                      }
                    },
                    onDoubleTap: () => _replaceBatsman(inn.nonStrikerId),
                  ),
                if (inn.currentBowlerId.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'Bowling: ${nameOf(inn.currentBowlerId)} ${formatBowlerLine(inn)}',
                      style: const TextStyle(
                        color: PitchTheme.onSurfaceVariant,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                  ),
                if (!inn.isComplete &&
                    inn.strikerId.isNotEmpty &&
                    inn.nonStrikerId.isNotEmpty)
                  const Padding(
                    padding: EdgeInsets.only(top: 4),
                    child: Text(
                      'Tap a name for strike • Double-tap to change player',
                      style: TextStyle(color: PitchTheme.outline, fontSize: 11),
                    ),
                  ),
                if (inn.events.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  ThisOverStrip(events: inn.events),
                ],
              ],
            ),
          ),
          const SizedBox(height: 12),
          if (needsOpeners)
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: PitchTheme.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: _chooseOpeners,
              icon: const Icon(Icons.play_arrow),
              label: const Text(
                'Select openers & bowler',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            )
          else if (inn.awaitingBatter && !inn.isComplete)
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: PitchTheme.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: _chooseNextBatter,
              icon: const Icon(Icons.person_add),
              label: const Text(
                'Select next batter',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            )
          else if (inn.awaitingBowler && !inn.isComplete)
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: PitchTheme.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(vertical: 14),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: _chooseBowler,
              icon: const Icon(Icons.sports_baseball),
              label: const Text(
                'Select bowler',
                style: TextStyle(fontWeight: FontWeight.w700),
              ),
            )
          else if (inn.isComplete)
            _completionCard()
          else
            ScoringPad(
              inn: inn,
              nameOf: nameOf,
              onRecord: _record,
            ),
          if (match.superOverInnings.length > 1) ...[
            const SizedBox(height: 14),
            _roundsSummary(),
          ],
        ],
      ),
    );
  }

  Widget _completionCard() {
    final winner = superOverWinnerId(match);
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: PitchTheme.cardDecoration(),
      child: Column(
        children: [
          Text(
            isFirstOfRound ? 'Innings complete' : 'Round $roundNo complete',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: PitchTheme.onSurface,
            ),
          ),
          const SizedBox(height: 10),
          if (isFirstOfRound)
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: PitchTheme.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 12,
                ),
              ),
              onPressed: _startNextInnings,
              icon: const Icon(Icons.play_arrow),
              label: Text('Start chase — target ${inn.totalRuns + 1}'),
            )
          else if (winner != null) ...[
            Text(
              '${store.teamName(winner)} won the Super Over',
              style: const TextStyle(
                color: PitchTheme.secondary,
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 10),
            FilledButton.icon(
              style: FilledButton.styleFrom(
                backgroundColor: PitchTheme.primary,
                foregroundColor: Colors.white,
                padding: const EdgeInsets.symmetric(
                  horizontal: 24,
                  vertical: 12,
                ),
              ),
              onPressed: () => Navigator.of(context).pop(),
              icon: const Icon(Icons.check_circle_outline),
              label: const Text('Done'),
            ),
          ] else ...[
            const Text(
              'Super Over tied',
              style: TextStyle(
                color: PitchTheme.error,
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 10),
            if (superOverNeedsAnotherRound(match))
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: PitchTheme.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 12,
                  ),
                ),
                onPressed: _startNextInnings,
                icon: const Icon(Icons.replay),
                label: const Text('Play another Super Over'),
              ),
          ],
        ],
      ),
    );
  }

  Widget _roundsSummary() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: PitchTheme.cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Super Overs So Far',
            style: TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 14,
              color: PitchTheme.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          for (var i = 0; i < match.superOverInnings.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Text(
                'Round ${i ~/ 2 + 1} • ${store.teamName(match.superOverInnings[i].battingTeamId)}: '
                '${match.superOverInnings[i].totalRuns}/${match.superOverInnings[i].wickets} '
                '(${oversText(match.superOverInnings[i].legalBalls, match.superOverInnings[i].ballsPerOver)} ov)',
                style: const TextStyle(
                  color: PitchTheme.onSurfaceVariant,
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
