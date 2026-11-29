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

    // Scoring guard (same as ScoringScreen): super-over balls
    // mutate the same match object, so no network may run while
    // this screen is open either (v1.4.4 light version).
    SyncService().scoringActive = true;
    if (match.superOverInnings.isEmpty) {
      startSuperOverInnings(match, 1);
    }
    _current = match.superOverInnings.length - 1;
  }

  @override
  void dispose() {
    // Scoring guard: super-over scoring closed — run the
    // local-only close (final local save, no push, no pull —
    // v1.4.5 fully local).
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

  /// Mirror of ScoringScreen._afterChange: recompute the match
  /// result (so a decided super over rewrites resultText), persist,
  /// and push live telemetry to viewers.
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

  Future<String?> _pickPlayer(String title, List<String> ids) {
    return showDialog<String>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(title),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.builder(
            shrinkWrap: true,
            itemCount: ids.length,
            itemBuilder: (c, i) => ListTile(
              title: Text(
                nameOf(ids[i]),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              onTap: () => Navigator.pop(c, ids[i]),
            ),
          ),
        ),
      ),
    );
  }

  Widget _playerDropdown(
    String label,
    List<String> ids,
    String? value,
    void Function(String?) onChanged,
  ) {
    return DropdownButtonFormField<String>(
      initialValue: value,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: label,
        filled: true,
        fillColor: PitchTheme.surfaceContainerLow,
        contentPadding: const EdgeInsets.symmetric(
          horizontal: 14,
          vertical: 12,
        ),
        border: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: PitchTheme.outlineVariant.withValues(alpha: 0.6),
          ),
        ),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(12),
          borderSide: BorderSide(
            color: PitchTheme.outlineVariant.withValues(alpha: 0.6),
          ),
        ),
      ),
      items: ids
          .map(
            (id) => DropdownMenuItem(
              value: id,
              child: Text(
                nameOf(id),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
            ),
          )
          .toList(),
      onChanged: onChanged,
    );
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
                  _playerDropdown(
                    'Striker',
                    battingXI,
                    striker,
                    (v) => setD(() => striker = v),
                  ),
                  const SizedBox(height: 14),
                  _playerDropdown(
                    'Non-striker',
                    battingXI,
                    nonStriker,
                    (v) => setD(() => nonStriker = v),
                  ),
                  const SizedBox(height: 14),
                  _playerDropdown(
                    'Bowler',
                    bowlingXI,
                    bowler,
                    (v) => setD(() => bowler = v),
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
    final picked = await _pickPlayer('Next batter', available);
    if (picked != null) {
      setNextBatter(inn, picked);
      await _afterChange();
    }
  }

  Future<void> _chooseBowler() async {
    final available =
        inn.bowlingXI.where((id) => id != inn.lastBowlerId).toList();
    final picked = await _pickPlayer('Bowler', available);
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
    final picked = await _pickPlayer('Replace ${nameOf(outId)} with', candidates);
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

  /// Unified ball dialog matching ScoringScreen (supports runs, optional wicket,
  /// fielder selector, and striker/non-striker out selector).
  Future<BallInput?> _ballDialog({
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
          title: Text(title),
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
                    _playerDropdown(
                      'Fielder',
                      bowlingXI,
                      fielder,
                      (v) => setD(() => fielder = v),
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

  Future<void> _startNextInnings() async {
    final next = startSuperOverInnings(match, match.superOverInnings.length + 1);
    _current = match.superOverInnings.indexOf(next);
    await _afterChange();
  }

  String _bowlerLine(InningsState inn) {
    final f = inn.bowling[inn.currentBowlerId];
    if (f == null) return '';
    return '${oversText(f.legalBalls, inn.ballsPerOver)}-${f.maidens}-${f.runs}-${f.wickets}';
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
                  _creaseRow(inn.strikerId, true, inn),
                if (inn.nonStrikerId.isNotEmpty)
                  _creaseRow(inn.nonStrikerId, false, inn),
                if (inn.currentBowlerId.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      'Bowling: ${nameOf(inn.currentBowlerId)} ${_bowlerLine(inn)}',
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
                  _thisOverRow(inn),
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
            _scoringPad(),
          if (match.superOverInnings.length > 1) ...[
            const SizedBox(height: 14),
            _roundsSummary(),
          ],
        ],
      ),
    );
  }

  Widget _creaseRow(String pid, bool striker, InningsState inn) {
    final f = inn.batting[pid];
    final row = Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          if (striker)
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
              nameOf(pid),
              style: TextStyle(
                fontWeight: striker ? FontWeight.w800 : FontWeight.w600,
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
    if (inn.isComplete) return row;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () async {
        if (setStrikeTo(inn, pid)) await _afterChange();
      },
      onDoubleTap: () => _replaceBatsman(pid),
      child: row,
    );
  }

  Widget _thisOverRow(InningsState inn) {
    if (inn.events.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 0,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        const Text(
          'This over: ',
          style: TextStyle(
            color: PitchTheme.outline,
            fontWeight: FontWeight.w700,
            fontSize: 12,
          ),
        ),
        ...inn.events.map(
          (e) => Container(
            margin: const EdgeInsets.only(right: 4),
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
            decoration: BoxDecoration(
              color: e.isWicket
                  ? PitchTheme.error
                  : (e.batRuns >= 4 && e.extraType == 'none'
                        ? PitchTheme.secondary
                        : PitchTheme.surfaceContainerLow),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text(
              e.display,
              style: TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: (e.isWicket || (e.batRuns >= 4 && e.extraType == 'none'))
                    ? Colors.white
                    : PitchTheme.onSurface,
              ),
            ),
          ),
        ),
      ],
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

  Widget _scoringPad() {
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
          onPressed: () => _record(BallInput(batRuns: runs)),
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
                    final input = await _ballDialog(
                      title: 'Other runs',
                      runsLabel: 'runs',
                    );
                    if (input != null) {
                      await _record(BallInput(batRuns: input.batRuns));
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
                    final input = await _ballDialog(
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
                      await _record(input);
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
              final input = await _ballDialog(
                title: 'Wide ball',
                runsLabel: 'extra runs beyond penalty',
                wicketTypes: const ['Stumped', 'Run Out'],
              );
              if (input != null) {
                await _record(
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
              final input = await _ballDialog(
                title: 'No ball',
                runsLabel: 'runs off the bat',
                wicketTypes: const ['Run Out'],
              );
              if (input != null) {
                await _record(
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
              final input = await _ballDialog(
                title: 'Byes',
                initialRuns: 1,
                runsLabel: 'byes',
                wicketTypes: const ['Run Out'],
              );
              if (input != null) {
                await _record(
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
              final input = await _ballDialog(
                title: 'Leg byes',
                initialRuns: 1,
                runsLabel: 'leg byes',
                wicketTypes: const ['Run Out'],
              );
              if (input != null) {
                await _record(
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
        const SizedBox(height: 8),
      ],
    );
  }
}
