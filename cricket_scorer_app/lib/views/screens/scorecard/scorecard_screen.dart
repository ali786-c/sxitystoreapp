// Match Centre: Summary / Scorecard / Stats / Super Stars / Balls / Info.
import 'dart:async';
import 'package:flutter/material.dart';

import 'package:cricket_scorer_app/models/models.dart';
import 'package:cricket_scorer_app/core/utils/nav_memory.dart';
import 'package:cricket_scorer_app/services/export/pdf_export.dart';
import 'package:cricket_scorer_app/services/share/poster_summary.dart';
import 'package:cricket_scorer_app/domain/scoring/scoring.dart';
import 'package:cricket_scorer_app/services/storage/store.dart';
import 'package:cricket_scorer_app/services/auth/auth_service.dart';
import 'package:cricket_scorer_app/services/share/summary_share.dart';
import 'package:cricket_scorer_app/core/theme/theme.dart' show copyToClipboard, shareBytes;
import 'package:cricket_scorer_app/core/theme/pitch_theme.dart';
import 'package:cricket_scorer_app/core/constants/preset_team_logos.dart';
import 'package:cricket_scorer_app/views/screens/scorecard/scorecard_edit_screen.dart';
import 'package:cricket_scorer_app/views/screens/scoring/super_over_screen.dart';
import 'package:cricket_scorer_app/views/screens/scoring/scoring_screen.dart';
import 'package:cricket_scorer_app/views/widgets/charts.dart';
import 'package:cricket_scorer_app/views/widgets/player_avatar.dart';
import 'package:cricket_scorer_app/views/widgets/potm_picker.dart';
import 'package:cricket_scorer_app/views/screens/teams/profile_screen.dart';
import 'package:cricket_scorer_app/views/screens/tournament/tournament_detail_screen.dart';
import 'package:cricket_scorer_app/services/sync/live_match_telemetry_hub.dart';
import 'package:cricket_scorer_app/main.dart' show HomeShell;

class ScorecardScreen extends StatefulWidget {
  final Store store;
  final Match match;
  final bool? isScorer;
  const ScorecardScreen({
    super.key,
    required this.store,
    required this.match,
    this.isScorer,
  });

  @override
  State<ScorecardScreen> createState() => _ScorecardScreenState();
}

class _ScorecardScreenState extends State<ScorecardScreen> {
  Store get store => widget.store;
  late Match match;

  @override
  void initState() {
    super.initState();
    match = widget.store.matchById(widget.match.id) ?? widget.match;
    final hasWinnerResult = match.resultText.isNotEmpty && match.status != 'noResult';
    final hasBothInningsDone = match.innings.length >= 2 && match.innings[1].isComplete;
    if ((hasWinnerResult || hasBothInningsDone) && match.status != 'completed') {
      match.status = 'completed';
      if (match.resultText.isEmpty) {
        final res = computeResult(match, store.teamName);
        if (res.isNotEmpty) match.resultText = res;
      }
      widget.store.persistMatchesOnly();
    }
    // Centralized Realtime Telemetry: accelerate polling to 2.2s heartbeat
    LiveMatchTelemetryHub.instance.setFocusedMatch(widget.match.id, store: widget.store);
    LiveMatchTelemetryHub.instance.addListener(_onHubNotification);
  }

  void _onHubNotification() {
    if (!mounted) return;
    final updated = widget.store.matchById(widget.match.id);
    if (updated != null && updated != match) {
      setState(() {
        match = updated;
      });
    }
  }

  @override
  void dispose() {
    LiveMatchTelemetryHub.instance.removeListener(_onHubNotification);
    LiveMatchTelemetryHub.instance.clearFocusedMatch(widget.match.id);
    super.dispose();
  }

  String nameOf(String id) => store.playerName(id);

  String get _tournamentName {
    final tid = match.tournamentId;
    if (tid == null) return '';
    return store.tournamentById(tid)?.name ?? '';
  }

  Future<void> _sharePdf(BuildContext context) async {
    final bytes = await buildScorecardPdf(
      match,
      nameOf,
      store.teamName,
      tournamentName: _tournamentName,
    );
    await shareBytes(
      'scorecard_${match.id}.pdf',
      bytes,
      text: '60Score scorecard',
    );
  }

  void _handleBack(BuildContext context) {
    if (Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
      return;
    }
    final tid = match.tournamentId;
    if (tid != null && tid.isNotEmpty) {
      final t = store.tournamentById(tid);
      if (t != null) {
        Navigator.of(context).pushAndRemoveUntil(
          MaterialPageRoute(
            builder: (_) => TournamentDetailScreen(store: store, tournament: t),
          ),
          (route) => route.isFirst,
        );
        return;
      }
    }
    Navigator.of(context).pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => HomeShell(store: store)),
      (route) => false,
    );
  }

  @override
  Widget build(BuildContext context) {
    return _ScorecardNavScope(
      matchId: match.id,
      child: _buildContent(context),
    );
  }

  Widget _buildContent(BuildContext context) {
    final isScorer = widget.isScorer ??
        (!store.isRemotePreview &&
            !AuthService().isRestrictedGuest &&
            store.matches.any((m) => m.id == match.id) &&
            match.canUserScore(store.effectiveUserId,
                userCode: store.effectiveUserCode));
    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, result) {
        if (didPop) return;
        _handleBack(context);
      },
      child: DefaultTabController(
        length: 6,
        child: Scaffold(
          backgroundColor: PitchTheme.surface,
          appBar: AppBar(
            backgroundColor: PitchTheme.surfaceContainerLowest,
            surfaceTintColor: Colors.transparent,
            elevation: 0,
            leading: IconButton(
              icon: const Icon(Icons.arrow_back, color: PitchTheme.primary),
              tooltip: 'Back',
              onPressed: () => _handleBack(context),
            ),
            iconTheme: const IconThemeData(color: PitchTheme.primary),
            titleTextStyle: const TextStyle(
              color: PitchTheme.onSurface,
              fontSize: 18,
              fontWeight: FontWeight.w800,
            ),
            title: const Text('Match Centre'),
          actions: [
            if (matchIsTied(match) && isScorer)
              IconButton(
                icon: const Icon(Icons.flash_on, color: PitchTheme.secondary),
                tooltip: 'Super Over',
                onPressed: () async {
                  await Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) =>
                          SuperOverScreen(store: store, match: match),
                    ),
                  );
                  if (context.mounted) {
                    (context as Element).markNeedsBuild();
                  }
                },
              ),
            if (match.status == 'completed' && isScorer)
              IconButton(
                icon: const Icon(Icons.edit_outlined, color: PitchTheme.primary),
                tooltip: 'Edit scorecard',
                onPressed: () async {
                  await Navigator.of(context).push(
                    MaterialPageRoute(
                      builder: (_) => ScorecardEditScreen(
                        store: store,
                        match: match,
                      ),
                    ),
                  );
                  if (context.mounted) {
                    (context as Element).markNeedsBuild();
                  }
                },
              ),
            if (match.status == 'completed' && isScorer)
              IconButton(
                icon: const Icon(Icons.delete_outline, color: PitchTheme.error),
                tooltip: 'Delete match',
                onPressed: () async {
                  final confirm = await showDialog<bool>(
                    context: context,
                    builder: (c) => AlertDialog(
                      backgroundColor: PitchTheme.surfaceContainerLowest,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                      title: const Text(
                        'Delete match?',
                        style: TextStyle(
                          color: PitchTheme.onSurface,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                      content: const Text(
                        'Delete this match and its scorecard? '
                        'This cannot be undone.',
                        style: TextStyle(color: PitchTheme.onSurfaceVariant),
                      ),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(c, false),
                          child: const Text(
                            'Cancel',
                            style: TextStyle(color: PitchTheme.outline),
                          ),
                        ),
                        FilledButton(
                          style: FilledButton.styleFrom(
                            backgroundColor: PitchTheme.error,
                            foregroundColor: Colors.white,
                          ),
                          onPressed: () => Navigator.pop(c, true),
                          child: const Text('Delete'),
                        ),
                      ],
                    ),
                  );
                  if (confirm == true && context.mounted) {
                    await store.deleteMatch(match.id);
                    if (context.mounted) Navigator.of(context).pop();
                  }
                },
              ),
            IconButton(
              icon: const Icon(Icons.copy_rounded, color: PitchTheme.primary),
              tooltip: 'Copy scorecard as text',
              onPressed: () async {
                await copyToClipboard(
                  scorecardText(match, nameOf, store.teamName),
                );
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(
                      content: Text('Scorecard copied to clipboard'),
                    ),
                  );
                }
              },
            ),
            IconButton(
              icon: const Icon(Icons.picture_as_pdf_outlined, color: PitchTheme.primary),
              tooltip: 'Share scorecard PDF',
              onPressed: () => _sharePdf(context),
            ),
          ],
          bottom: TabBar(
            isScrollable: true,
            indicatorColor: PitchTheme.secondary,
            indicatorWeight: 3,
            labelColor: PitchTheme.primary,
            unselectedLabelColor: PitchTheme.outline,
            labelStyle: const TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 13,
            ),
            unselectedLabelStyle: const TextStyle(
              fontWeight: FontWeight.w600,
              fontSize: 13,
            ),
            dividerColor: PitchTheme.surfaceContainerLow,
            tabs: const [
              Tab(text: 'Summary'),
              Tab(text: 'Scorecard'),
              Tab(text: 'Stats'),
              Tab(text: 'Super Stars'),
              Tab(text: 'Balls'),
              Tab(text: 'Info'),
            ],
          ),
        ),
        body: TabBarView(
          children: [
            _SummaryTab(store: store, match: match, isScorer: isScorer),
            _scorecardTab(context),
            _chartsTab(),
            _SuperStarsTab(store: store, match: match),
            _BallsTab(store: store, match: match, isScorer: isScorer),
            _InfoTab(store: store, match: match),
          ],
        ),
        bottomNavigationBar: (match.status == 'live' || match.status == 'upcoming')
            ? Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                decoration: BoxDecoration(
                  color: PitchTheme.surfaceContainerLowest,
                  boxShadow: PitchTheme.cardShadow,
                  border: Border(top: BorderSide(color: PitchTheme.surfaceContainerLow)),
                ),
                child: SafeArea(
                  child: isScorer
                      ? FilledButton.icon(
                          style: FilledButton.styleFrom(
                            backgroundColor: PitchTheme.primary,
                            foregroundColor: PitchTheme.tertiaryFixed,
                            padding: const EdgeInsets.symmetric(vertical: 12),
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                          ),
                          onPressed: () {
                            Navigator.push(
                              context,
                              MaterialPageRoute(
                                builder: (_) => ScoringScreen(store: store, match: match),
                              ),
                            );
                          },
                          icon: const Icon(Icons.sports_cricket, size: 20),
                          label: const Text(
                            'Resume Live Ball-by-Ball Scoring',
                            style: TextStyle(fontWeight: FontWeight.w900, fontSize: 14),
                          ),
                        )
                      : Container(
                          padding: const EdgeInsets.symmetric(vertical: 9, horizontal: 14),
                          decoration: BoxDecoration(
                            color: PitchTheme.surfaceContainerLowest,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: PitchTheme.outlineVariant.withValues(alpha: 0.5)),
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.03),
                                blurRadius: 6,
                                offset: const Offset(0, 2),
                              ),
                            ],
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 9,
                                height: 9,
                                decoration: const BoxDecoration(
                                  color: PitchTheme.error,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Live Telemetry • Auto-Updating',
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.3,
                                    color: PitchTheme.onSurface,
                                  ),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              Container(
                                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
                                decoration: BoxDecoration(
                                  color: PitchTheme.secondaryContainer.withValues(alpha: 0.35),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: const Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(Icons.wifi_tethering, size: 12, color: PitchTheme.secondary),
                                    SizedBox(width: 4),
                                    Text(
                                      'REALTIME',
                                      style: TextStyle(
                                        fontSize: 9.5,
                                        fontWeight: FontWeight.w900,
                                        color: PitchTheme.onSecondaryContainer,
                                        letterSpacing: 0.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                ),
              )
            : null,
      ),
    ));
  }

  // ---------------- Scorecard tab ----------------

  Widget _scorecardTab(BuildContext context) {
    return _ScorecardTabBody(
      store: store,
      match: match,
      nameOf: nameOf,
    );
  }

  Widget _bigActionButton(
    BuildContext context, {
    required IconData icon,
    required String title,
    required String subtitle,
    required Color color,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(14),
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
        decoration: BoxDecoration(
          color: PitchTheme.surfaceContainerLowest,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: PitchTheme.surfaceContainerLow),
          boxShadow: PitchTheme.cardShadow,
        ),
        child: Row(
          children: [
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: color.withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, color: color, size: 22),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: PitchTheme.onSurface,
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                    ),
                  ),
                  Text(
                    subtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: PitchTheme.outline,
                      fontSize: 11,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _matchHeaderCard() {
    final date = match.dateIso.isNotEmpty ? match.dateIso : '';
    final venue = match.venue.isNotEmpty ? match.venue : 'TBD';
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: PitchTheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        boxShadow: PitchTheme.cardShadow,
        border: Border.all(color: PitchTheme.surfaceContainerLow),
      ),
      child: Column(
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              CaptainAvatar(store: store, teamId: match.teamAId),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  '${store.teamName(match.teamAId)} vs ${store.teamName(match.teamBId)}',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.w900,
                    color: PitchTheme.onSurface,
                  ),
                ),
              ),
              const SizedBox(width: 12),
              CaptainAvatar(store: store, teamId: match.teamBId),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              if (date.isNotEmpty) _metaChip(Icons.calendar_month, date),
              _metaChip(Icons.sports_cricket, '${match.oversLimit} overs'),
              _metaChip(Icons.location_on_outlined, venue),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Toss: ${store.teamName(match.tossWinnerId)} chose to ${match.tossDecision} first',
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: PitchTheme.onSurfaceVariant,
              fontSize: 12,
              fontWeight: FontWeight.w500,
            ),
          ),
          if (match.resultText.isNotEmpty) ...[
            const SizedBox(height: 10),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              decoration: BoxDecoration(
                color: PitchTheme.secondaryContainer.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: PitchTheme.secondaryContainer.withValues(alpha: 0.8),
                ),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  const Icon(
                    Icons.emoji_events,
                    size: 16,
                    color: PitchTheme.onSecondaryContainer,
                  ),
                  const SizedBox(width: 6),
                  Flexible(
                    child: Text(
                      match.resultText,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        color: PitchTheme.onSecondaryContainer,
                        fontWeight: FontWeight.w800,
                        fontSize: 13,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _metaChip(IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: PitchTheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: PitchTheme.secondary),
          const SizedBox(width: 4),
          Text(
            text,
            style: const TextStyle(
              color: PitchTheme.onSurfaceVariant,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }

  Widget _inningsCard(InningsState inn, int idx) {
    final ordinal = idx == 0
        ? '1st'
        : idx == 1
            ? '2nd'
            : '${idx + 1}th';
    return Container(
      decoration: BoxDecoration(
        color: PitchTheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        boxShadow: PitchTheme.cardShadow,
        border: Border.all(color: PitchTheme.surfaceContainerLow),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 8),
            child: Row(
              children: [
                CaptainAvatar(store: store, teamId: inn.battingTeamId),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        store.teamName(inn.battingTeamId),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: PitchTheme.onSurface,
                        ),
                      ),
                      Text(
                        '$ordinal Innings',
                        style: const TextStyle(
                          color: PitchTheme.outline,
                          fontSize: 11,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: PitchTheme.primaryContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    '${inn.totalRuns}/${inn.wickets} (${oversText(inn.legalBalls, inn.ballsPerOver)} ov)',
                    style: const TextStyle(
                      color: PitchTheme.tertiaryFixed,
                      fontWeight: FontWeight.w900,
                      fontSize: 14,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          _sectionHeader(Icons.sports_cricket, 'Batting'),
          _battingTableNew(inn),
          const SizedBox(height: 6),
          _sectionHeader(Icons.sports_baseball, 'Bowling'),
          _bowlingTableNew(inn),
          const SizedBox(height: 6),
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.handshake_outlined,
                  size: 16,
                  color: PitchTheme.secondary,
                ),
                const SizedBox(width: 6),
                const Text(
                  'Partnerships  ',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: PitchTheme.onSurface,
                    fontSize: 12,
                  ),
                ),
                Expanded(
                  child: Text(
                    partnerships(inn).isEmpty
                        ? '-'
                        : partnerships(inn)
                            .map(
                              (p) =>
                                  '${nameOf(p.batter1Id)} & ${nameOf(p.batter2Id)}: ${p.runs} (${p.balls})${p.unbroken ? ' *' : ''}',
                            )
                            .join('  \u2022  '),
                    style: const TextStyle(
                      color: PitchTheme.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionHeader(IconData icon, label) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: PitchTheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(icon, size: 16, color: PitchTheme.secondary),
          const SizedBox(width: 8),
          Text(
            label,
            style: const TextStyle(
              fontWeight: FontWeight.w800,
              fontSize: 13,
              color: PitchTheme.primary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _tableHeaderRow(List<String> cols, List<int> flex) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
      child: Row(
        children: [
          for (var i = 0; i < cols.length; i++)
            Expanded(
              flex: flex[i],
              child: Text(
                cols[i],
                textAlign: i == 0 ? TextAlign.left : TextAlign.right,
                style: const TextStyle(
                  color: PitchTheme.outline,
                  fontSize: 11,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _battingTableNew(InningsState inn) {
    final batted = inn.battingXI
        .where((pid) => inn.batting[pid]?.batted ?? false)
        .toList();
    final dnb = inn.battingXI
        .where((pid) => !(inn.batting[pid]?.batted ?? false))
        .map(nameOf)
        .toList();
    return Column(
      children: [
        _tableHeaderRow(
          const ['Batter', 'R', 'B', '4s', '6s', 'SR'],
          const [5, 2, 2, 2, 2, 3],
        ),
        for (final pid in batted) _battingRowNew(inn, pid),
        if (dnb.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 6, 14, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(
                  Icons.group_outlined,
                  size: 16,
                  color: PitchTheme.outline,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Did not bat (${dnb.length} players): ${dnb.join(', ')}',
                    style: const TextStyle(
                      color: PitchTheme.outline,
                      fontSize: 11,
                    ),
                  ),
                ),
              ],
            ),
          ),
        Padding(
          padding: const EdgeInsets.fromLTRB(14, 4, 14, 8),
          child: Row(
            children: [
              const Text(
                'Extras: ',
                style: TextStyle(
                  fontWeight: FontWeight.w700,
                  color: PitchTheme.onSurface,
                  fontSize: 12,
                ),
              ),
              Expanded(
                child: Text(
                  '${inn.extrasTotal} (wd ${inn.widesRuns}, nb ${inn.noBallRuns}, b ${inn.byeRuns}, lb ${inn.legByeRuns})',
                  style: const TextStyle(
                    color: PitchTheme.onSurfaceVariant,
                    fontSize: 12,
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _battingRowNew(InningsState inn, String pid) {
    final f = inn.batting[pid]!;
    final sr = f.balls == 0
        ? '-'
        : (f.runs * 100 / f.balls).toStringAsFixed(1);
    final pl = store.findPlayer(pid);
    final rowPhoto = store.photoForPlayer(pid);
    final figures = [
      '${f.runs}',
      '${f.balls}',
      '${f.fours}',
      '${f.sixes}',
      sr,
    ];
    return Builder(
      builder: (context) => InkWell(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ProfileScreen(
              store: store,
              playerId: pid,
              playerName: nameOf(pid),
            ),
          ),
        ),
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Row(
            children: [
              Expanded(
                flex: 5,
                child: Row(
                  children: [
                    PlayerAvatar(
                      photoBase64: rowPhoto.isEmpty ? null : rowPhoto,
                      role: pl?.role ?? 'Batter',
                      name: nameOf(pid),
                      radius: 14,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Flexible(
                                child: Text(
                                  nameOf(pid),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: PitchTheme.onSurface,
                                    fontWeight: (inn.strikerId == pid && !f.out)
                                        ? FontWeight.w900
                                        : FontWeight.w700,
                                    fontSize: 13,
                                  ),
                                ),
                              ),
                              if (inn.strikerId == pid && !f.out && match.status == 'live') ...[
                                const SizedBox(width: 4),
                                const Icon(
                                  Icons.sports_cricket,
                                  size: 13,
                                  color: PitchTheme.secondary,
                                ),
                              ],
                            ],
                          ),
                          Text(
                            batFigStatusText(f, nameOf),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10,
                              fontWeight:
                                  f.out ? FontWeight.w500 : FontWeight.w700,
                              color: f.out
                                  ? PitchTheme.outline
                                  : PitchTheme.secondary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
              for (var i = 0; i < figures.length; i++)
                Expanded(
                  flex: i == 4 ? 3 : 2,
                  child: Text(
                    figures[i],
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      color: i == 0
                          ? PitchTheme.onSurface
                          : PitchTheme.onSurfaceVariant,
                      fontWeight: i == 0 ? FontWeight.w800 : FontWeight.w500,
                      fontSize: 12,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _bowlingTableNew(InningsState inn) {
    final bowlers = inn.bowling.keys
        .where((pid) {
          final f = inn.bowling[pid]!;
          return f.legalBalls > 0 || f.wides > 0 || f.noBalls > 0;
        })
        .toList();
    return Column(
      children: [
        _tableHeaderRow(
          const ['Bowler', 'O', 'M', 'R', 'W', 'Econ'],
          const [5, 2, 2, 2, 2, 3],
        ),
        for (final pid in bowlers) _bowlingRowNew(inn, pid),
        const SizedBox(height: 4),
      ],
    );
  }

  Widget _bowlingRowNew(InningsState inn, String pid) {
    final f = inn.bowling[pid]!;
    final econ = f.legalBalls == 0
        ? '-'
        : (f.runs * inn.ballsPerOver / f.legalBalls).toStringAsFixed(2);
    final pl = store.findPlayer(pid);
    final rowPhoto = store.photoForPlayer(pid);
    final figures = [
      oversText(f.legalBalls, inn.ballsPerOver),
      '${f.maidens}',
      '${f.runs}',
      '${f.wickets}',
      econ,
    ];
    return Builder(
      builder: (context) => InkWell(
        onTap: () => Navigator.push(
          context,
          MaterialPageRoute(
            builder: (_) => ProfileScreen(
              store: store,
              playerId: pid,
              playerName: nameOf(pid),
            ),
          ),
        ),
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Row(
            children: [
              Expanded(
                flex: 5,
                child: Row(
                  children: [
                    PlayerAvatar(
                      photoBase64: rowPhoto.isEmpty ? null : rowPhoto,
                      role: pl?.role ?? 'Bowler',
                      name: nameOf(pid),
                      radius: 14,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        nameOf(pid),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: PitchTheme.onSurface,
                          fontWeight: FontWeight.w700,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              for (var i = 0; i < figures.length; i++)
                Expanded(
                  flex: i == 4 ? 3 : 2,
                  child: Text(
                    figures[i],
                    textAlign: TextAlign.right,
                    style: TextStyle(
                      color: i == 3 && f.wickets > 0
                          ? PitchTheme.error
                          : PitchTheme.onSurfaceVariant,
                      fontWeight: i == 3 && f.wickets > 0
                          ? FontWeight.w800
                          : FontWeight.w500,
                      fontSize: 12,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  // ---------------- Stats tab (charts) ----------------

  Widget _chartsTab() {
    if (match.innings.isEmpty) {
      return const Center(
        child: Text(
          'No data yet.',
          style: TextStyle(color: PitchTheme.outline),
        ),
      );
    }
    final i1 = match.innings[0];
    final i2 = match.innings.length > 1 ? match.innings[1] : null;
    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: PitchTheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(16),
            boxShadow: PitchTheme.cardShadow,
            border: Border.all(color: PitchTheme.surfaceContainerLow),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Runs Comparison (worm)',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                  color: PitchTheme.onSurface,
                ),
              ),
              const SizedBox(height: 10),
              WormChart(
                innings1: wormData(i1),
                innings2: i2 != null ? wormData(i2) : const [],
                label1: store.teamName(i1.battingTeamId),
                label2: i2 != null ? store.teamName(i2.battingTeamId) : '',
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: PitchTheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(16),
            boxShadow: PitchTheme.cardShadow,
            border: Border.all(color: PitchTheme.surfaceContainerLow),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Over Comparison (Manhattan)',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                  color: PitchTheme.onSurface,
                ),
              ),
              const SizedBox(height: 10),
              ManhattanChart(
                innings1: manhattanData(i1),
                innings2: i2 != null ? manhattanData(i2) : const [],
                label1: store.teamName(i1.battingTeamId),
                label2: i2 != null ? store.teamName(i2.battingTeamId) : '',
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: PitchTheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(16),
            boxShadow: PitchTheme.cardShadow,
            border: Border.all(color: PitchTheme.surfaceContainerLow),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Wagon Wheel',
                style: TextStyle(
                  fontWeight: FontWeight.w800,
                  fontSize: 15,
                  color: PitchTheme.onSurface,
                ),
              ),
              for (final inn in match.innings) ...[
                const SizedBox(height: 12),
                Text(
                  store.teamName(inn.battingTeamId),
                  style: const TextStyle(
                    color: PitchTheme.secondary,
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                  ),
                ),
                const SizedBox(height: 6),
                _WagonForInnings(inn: inn, nameOf: nameOf),
              ],
            ],
          ),
        ),
        const SizedBox(height: 20),
      ],
    );
  }
}

// ---------------- Summary tab ----------------

class _SummaryTab extends StatelessWidget {
  final Store store;
  final Match match;
  final bool isScorer;
  const _SummaryTab({
    required this.store,
    required this.match,
    this.isScorer = true,
  });

  String nameOf(String id) => store.playerName(id);

  @override
  Widget build(BuildContext context) {
    final result = match.resultText.isNotEmpty
        ? match.resultText
        : computeResult(match, store.teamName);
    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        _broadcastSummaryCard(context, result),
        const SizedBox(height: 14),
        if (match.status != 'live')
          for (final inn in match.innings) ...[
            _inningsCard(inn),
            const SizedBox(height: 12),
          ],
        if (result.isNotEmpty)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: PitchTheme.secondaryContainer.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: PitchTheme.secondaryContainer.withValues(alpha: 0.8),
              ),
            ),
            child: Row(
              children: [
                const Icon(
                  Icons.emoji_events,
                  color: PitchTheme.onSecondaryContainer,
                  size: 22,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    result,
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14,
                      color: PitchTheme.onSecondaryContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
        if (match.manOfMatchId.isNotEmpty) ...[
          const SizedBox(height: 12),
          Container(
            decoration: BoxDecoration(
              color: PitchTheme.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(16),
              boxShadow: PitchTheme.cardShadow,
              border: Border.all(color: PitchTheme.surfaceContainerLow),
            ),
            padding: const EdgeInsets.all(14),
            child: Builder(builder: (context) {
              final pid = match.manOfMatchId;
              final pl = store.findPlayer(pid);
              final potmPhoto = store.photoForPlayer(pid);
              var runs = 0, balls = 0, wkts = 0;
              for (final inn in match.innings) {
                final bf = inn.batting[pid];
                if (bf != null && bf.batted) {
                  runs += bf.runs;
                  balls += bf.balls;
                }
                final wf = inn.bowling[pid];
                if (wf != null && wf.legalBalls > 0) wkts += wf.wickets;
              }
              var teamName = '';
              for (final t in store.teams) {
                if (t.players.any((p) => p.id == pid)) {
                  teamName = t.name;
                  break;
                }
              }
              final figLine = [
                if (runs > 0 || balls > 0) '$runs ($balls)',
                if (wkts > 0) '$wkts wkt${wkts == 1 ? '' : 's'}',
              ].join('  •  ');
              return Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Expanded(
                    child: InkWell(
                      onTap: () => Navigator.push(
                        context,
                        MaterialPageRoute(
                          builder: (_) => ProfileScreen(
                            store: store,
                            playerId: pid,
                            playerName: nameOf(pid),
                          ),
                        ),
                      ),
                      borderRadius: BorderRadius.circular(12),
                      child: Row(
                        children: [
                          PlayerAvatar(
                            photoBase64: potmPhoto.isEmpty ? null : potmPhoto,
                            role: pl?.role ?? 'Batter',
                            name: nameOf(pid),
                            radius: 34,
                            fallbackIcon: Icons.person,
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Text(
                                  'PLAYER OF THE MATCH',
                                  style: TextStyle(
                                    color: PitchTheme.secondary,
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  nameOf(pid),
                                  style: const TextStyle(
                                    fontSize: 17,
                                    fontWeight: FontWeight.w900,
                                    color: PitchTheme.onSurface,
                                  ),
                                ),
                                if (teamName.isNotEmpty)
                                  Text(
                                    teamName,
                                    style: const TextStyle(
                                      color: PitchTheme.outline,
                                      fontSize: 12,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                if (figLine.isNotEmpty) ...[
                                  const SizedBox(height: 4),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: PitchTheme.surfaceContainerLow,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      figLine,
                                      style: const TextStyle(
                                        color: PitchTheme.primary,
                                        fontSize: 12,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  if (isScorer)
                    IconButton(
                      icon: const Icon(
                        Icons.edit_outlined,
                        size: 20,
                        color: PitchTheme.outline,
                      ),
                      tooltip: 'Change Player of the Match',
                      onPressed: () async {
                        final picked = await showPotmPickerDialog(
                          context,
                          store,
                          match,
                        );
                        if (picked != null && picked.isNotEmpty) {
                          match.manOfMatchId = picked;
                          await store.persistMatchesOnly();
                          if (context.mounted) {
                            (context as Element).markNeedsBuild();
                          }
                        }
                      },
                    ),
                ],
              );
            }),
          ),
        ],
        const SizedBox(height: 14),
        Row(
          children: [
            Expanded(
              child: FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: PitchTheme.primary,
                  foregroundColor: Colors.white,
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () async {
                  final tid = match.tournamentId;
                  final tname = tid == null
                      ? ''
                      : (store.tournamentById(tid)?.name ?? '');
                  final bytes = await buildScorecardPdf(
                    match,
                    nameOf,
                    store.teamName,
                    tournamentName: tname,
                  );
                  await shareBytes(
                    'scorecard_${match.id}.pdf',
                    bytes,
                    text: '60Score match report',
                  );
                },
                icon: const Icon(Icons.picture_as_pdf, size: 18),
                label: const Text(
                  'Share Report',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: OutlinedButton.icon(
                style: OutlinedButton.styleFrom(
                  foregroundColor: PitchTheme.primary,
                  side: const BorderSide(color: PitchTheme.outlineVariant),
                  padding: const EdgeInsets.symmetric(vertical: 13),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: () => shareMatchSummaryImage(context, store, match),
                icon: const Icon(Icons.image_outlined, size: 18),
                label: const Text(
                  'Summary Image',
                  style: TextStyle(fontWeight: FontWeight.w800),
                ),
              ),
            ),
          ],
        ),
        if (matchHasPosterFigures(match)) ...[
          const SizedBox(height: 10),
          SizedBox(
            width: double.infinity,
            child: OutlinedButton.icon(
              style: OutlinedButton.styleFrom(
                foregroundColor: PitchTheme.secondary,
                side: const BorderSide(color: PitchTheme.secondary),
                padding: const EdgeInsets.symmetric(vertical: 13),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              onPressed: () => shareMatchPosterImage(context, store, match),
              icon: const Icon(Icons.share_outlined, size: 18),
              label: const Text(
                'Share Poster Summary',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
          ),
        ],
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _broadcastSummaryCard(BuildContext context, String result) {
    final tA = store.teamById(match.teamAId);
    final tB = store.teamById(match.teamBId);
    final teamAName = tA?.name ?? store.teamName(match.teamAId);
    final teamBName = tB?.name ?? store.teamName(match.teamBId);
    final teamACode = tA?.displayCode ??
        (teamAName.length >= 2
            ? teamAName.substring(0, 2).toUpperCase()
            : teamAName.toUpperCase());
    final teamBCode = tB?.displayCode ??
        (teamBName.length >= 2
            ? teamBName.substring(0, 2).toUpperCase()
            : teamBName.toUpperCase());

    final bpo = match.ballsPerOver > 0 ? match.ballsPerOver : 6;
    String scoreA = 'Yet to bat';
    String oversA = '';
    String scoreB = 'Yet to bat';
    String oversB = '';
    for (final inn in match.innings) {
      final s = '${inn.totalRuns}/${inn.wickets}';
      final ov = '(${inn.legalBalls ~/ bpo}.${inn.legalBalls % bpo})';
      if (inn.battingTeamId == match.teamAId) {
        scoreA = s;
        oversA = ov;
      } else {
        scoreB = s;
        oversB = ov;
      }
    }

    final isLive = match.status == 'live';
    final activeInn = match.innings.isNotEmpty ? match.innings.last : null;
    final activeBattingId = activeInn?.battingTeamId ?? '';
    final battingCode = activeBattingId == match.teamAId ? teamACode : teamBCode;
    final bowlingCode = activeBattingId == match.teamAId ? teamBCode : teamACode;

    // Equation line
    String equationText = '';
    if (isLive && activeInn != null) {
      final crr = activeInn.legalBalls > 0
          ? (activeInn.totalRuns * bpo / activeInn.legalBalls).toStringAsFixed(2)
          : '0.00';
      if (activeInn.target > 0) {
        final need = activeInn.target - activeInn.totalRuns;
        final ballsLeft = (match.oversLimit * bpo) - activeInn.legalBalls;
        final ovRem = ballsLeft > 0 ? '${ballsLeft ~/ bpo}.${ballsLeft % bpo}' : '0.0';
        final rrr = (ballsLeft > 0 && need > 0)
            ? (need * bpo / ballsLeft).toStringAsFixed(2)
            : '0.00';
        equationText = need > 0
            ? '$battingCode need $need runs in $ovRem overs to win • CRR: $crr RRR: $rrr'
            : '$battingCode reached target • CRR: $crr';
      } else {
        equationText = '1st Innings • CRR: $crr • ${match.oversLimit} Overs';
      }
    } else if (result.isNotEmpty) {
      equationText = result;
    }

    // Meta line (Tournament / Title / Overs / Venue)
    final tournName = (match.tournamentId != null
            ? store.tournamentById(match.tournamentId!)?.name
            : null) ??
        '';
    final metaParts = <String>[
      if (match.matchTitle.isNotEmpty) match.matchTitle,
      if (tournName.isNotEmpty) tournName,
      if (match.oversLimit > 0) '${match.oversLimit} Overs',
      if (match.venue.isNotEmpty) match.venue,
    ];

    // Live batting & bowling figures
    final strikerId = activeInn?.strikerId ?? '';
    final nonStrikerId = activeInn?.nonStrikerId ?? '';
    final sf = (activeInn != null && strikerId.isNotEmpty)
        ? activeInn.batting[strikerId]
        : null;
    final nsf = (activeInn != null && nonStrikerId.isNotEmpty)
        ? activeInn.batting[nonStrikerId]
        : null;

    final bowlerId = activeInn?.currentBowlerId ?? '';
    final lastBowlerId = activeInn?.lastBowlerId ?? '';
    final bf = (activeInn != null && bowlerId.isNotEmpty)
        ? activeInn.bowling[bowlerId]
        : null;
    final lbf = (activeInn != null &&
            lastBowlerId.isNotEmpty &&
            lastBowlerId != bowlerId)
        ? activeInn.bowling[lastBowlerId]
        : null;

    final showCrease = isLive &&
        activeInn != null &&
        !activeInn.isComplete &&
        (strikerId.isNotEmpty || nonStrikerId.isNotEmpty || bowlerId.isNotEmpty);

    return Container(
      decoration: PitchTheme.cardDecoration(isLive: isLive),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // ── Top 2-Team Broadcast Showdown ──
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // LEFT: Team A
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        PresetTeamLogoBadge(
                          logoKey: tA?.logo ?? '',
                          teamName: teamAName,
                          size: 44,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                scoreA,
                                style: TextStyle(
                                  fontSize: oversA.isEmpty ? 13 : 20,
                                  fontWeight: FontWeight.w900,
                                  color: oversA.isEmpty
                                      ? PitchTheme.slateSubdued
                                      : (isLive && activeBattingId == match.teamAId
                                          ? PitchTheme.sportsEmerald
                                          : PitchTheme.slateHeading),
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (oversA.isNotEmpty)
                                Text(
                                  oversA,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: PitchTheme.slateSubdued,
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      teamAName,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: PitchTheme.slateHeading,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              // RIGHT: Team B
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.end,
                            children: [
                              Text(
                                scoreB,
                                textAlign: TextAlign.end,
                                style: TextStyle(
                                  fontSize: oversB.isEmpty ? 13 : 20,
                                  fontWeight: FontWeight.w900,
                                  color: oversB.isEmpty
                                      ? PitchTheme.slateSubdued
                                      : (isLive && activeBattingId == match.teamBId
                                          ? PitchTheme.sportsEmerald
                                          : PitchTheme.slateHeading),
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                              if (oversB.isNotEmpty)
                                Text(
                                  oversB,
                                  textAlign: TextAlign.end,
                                  style: const TextStyle(
                                    fontSize: 12,
                                    fontWeight: FontWeight.w700,
                                    color: PitchTheme.slateSubdued,
                                  ),
                                ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 10),
                        PresetTeamLogoBadge(
                          logoKey: tB?.logo ?? '',
                          teamName: teamBName,
                          size: 44,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      teamBName,
                      textAlign: TextAlign.end,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: PitchTheme.slateHeading,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),

          // ── Centered Equation & Match Meta ──
          if (equationText.isNotEmpty) ...[
            const SizedBox(height: 12),
            Text(
              equationText,
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: isLive ? PitchTheme.slateHeading : PitchTheme.sportsEmerald,
              ),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
            ),
          ],
          if (metaParts.isNotEmpty) ...[
            const SizedBox(height: 4),
            Text(
              metaParts.join(' • '),
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: PitchTheme.slateSubdued,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],

          // ── Tabular Batting & Bowling Tables (Pic 2 Style, Responsive) ──
          if (showCrease) ...[
            const Divider(height: 22, color: PitchTheme.hairlineBorder),
            if (strikerId.isNotEmpty || nonStrikerId.isNotEmpty) ...[
              _summaryTableHeader(
                label: 'Batter',
                cols: const ['R', 'B', '4s', '6s', 'SR'],
              ),
              if (strikerId.isNotEmpty)
                _summaryBatterRow(
                  name: '${nameOf(strikerId)} *',
                  fig: sf,
                  isActive: true,
                ),
              if (nonStrikerId.isNotEmpty)
                _summaryBatterRow(
                  name: nameOf(nonStrikerId),
                  fig: nsf,
                  isActive: false,
                ),
            ],
            if (bowlerId.isNotEmpty || lbf != null) ...[
              const SizedBox(height: 12),
              _summaryTableHeader(
                label: 'Bowler',
                cols: const ['O', 'M', 'R', 'W', 'ECO'],
              ),
              if (bowlerId.isNotEmpty)
                _summaryBowlerRow(
                  name: '${nameOf(bowlerId)} *',
                  fig: bf,
                  bpo: bpo,
                  isActive: true,
                ),
              if (lbf != null)
                _summaryBowlerRow(
                  name: nameOf(lastBowlerId),
                  fig: lbf,
                  bpo: bpo,
                  isActive: false,
                ),
            ],
          ],
          if (activeInn != null && activeInn.fallOfWickets.isNotEmpty) ...[
            const Divider(height: 22, color: PitchTheme.hairlineBorder),
            const Text(
              'Fall of Wickets',
              style: TextStyle(
                fontSize: 12.5,
                fontWeight: FontWeight.w800,
                color: PitchTheme.slateHeading,
              ),
            ),
            const SizedBox(height: 6),
            Text.rich(
              TextSpan(
                children: [
                  for (var i = 0; i < activeInn.fallOfWickets.length; i++) ...[
                    if (i > 0)
                      const TextSpan(
                        text: '  •  ',
                        style: TextStyle(
                          fontSize: 12,
                          color: PitchTheme.slateSubdued,
                        ),
                      ),
                    TextSpan(
                      text:
                          '${activeInn.fallOfWickets[i].runs}/${activeInn.fallOfWickets[i].wicketNo}',
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w800,
                        color: PitchTheme.slateHeading,
                      ),
                    ),
                    TextSpan(
                      text:
                          ' (${nameOf(activeInn.fallOfWickets[i].playerId)}, ${activeInn.fallOfWickets[i].overText} ov)',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w500,
                        color: PitchTheme.slateSubdued,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _summaryTableHeader({
    required String label,
    required List<String> cols,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: PitchTheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                color: PitchTheme.slateSubdued,
              ),
            ),
          ),
          for (var i = 0; i < cols.length; i++)
            Expanded(
              flex: i == cols.length - 1 ? 3 : 2,
              child: Text(
                cols[i],
                textAlign: TextAlign.right,
                style: const TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w800,
                  color: PitchTheme.slateSubdued,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _summaryBatterRow({
    required String name,
    required BatFig? fig,
    required bool isActive,
  }) {
    final runs = fig?.runs ?? 0;
    final balls = fig?.balls ?? 0;
    final fours = fig?.fours ?? 0;
    final sixes = fig?.sixes ?? 0;
    final sr = balls == 0 ? '0.00' : (runs * 100 / balls).toStringAsFixed(2);
    final numStyle = const TextStyle(
      fontSize: 12.5,
      fontWeight: FontWeight.w600,
      color: PitchTheme.slateHeading,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: Text(
              name,
              style: TextStyle(
                fontSize: 13,
                fontWeight: isActive ? FontWeight.w800 : FontWeight.w700,
                color: isActive ? PitchTheme.sportsEmerald : PitchTheme.slateHeading,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Expanded(
            flex: 2,
            child: Text(
              '$runs',
              textAlign: TextAlign.right,
              style: numStyle.copyWith(fontWeight: FontWeight.w900),
            ),
          ),
          Expanded(flex: 2, child: Text('$balls', textAlign: TextAlign.right, style: numStyle)),
          Expanded(flex: 2, child: Text('$fours', textAlign: TextAlign.right, style: numStyle)),
          Expanded(flex: 2, child: Text('$sixes', textAlign: TextAlign.right, style: numStyle)),
          Expanded(flex: 3, child: Text(sr, textAlign: TextAlign.right, style: numStyle)),
        ],
      ),
    );
  }

  Widget _summaryBowlerRow({
    required String name,
    required BowlFig? fig,
    required int bpo,
    required bool isActive,
  }) {
    final balls = fig?.legalBalls ?? 0;
    final overs = '${balls ~/ bpo}.${balls % bpo}';
    final maidens = fig?.maidens ?? 0;
    final runs = fig?.runs ?? 0;
    final wickets = fig?.wickets ?? 0;
    final eco = balls == 0 ? '0.00' : (runs * bpo / balls).toStringAsFixed(2);
    final numStyle = const TextStyle(
      fontSize: 12.5,
      fontWeight: FontWeight.w600,
      color: PitchTheme.slateHeading,
    );

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: Text(
              name,
              style: TextStyle(
                fontSize: 13,
                fontWeight: isActive ? FontWeight.w800 : FontWeight.w700,
                color: isActive ? PitchTheme.sportsEmerald : PitchTheme.slateHeading,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          Expanded(flex: 2, child: Text(overs, textAlign: TextAlign.right, style: numStyle)),
          Expanded(flex: 2, child: Text('$maidens', textAlign: TextAlign.right, style: numStyle)),
          Expanded(flex: 2, child: Text('$runs', textAlign: TextAlign.right, style: numStyle)),
          Expanded(
            flex: 2,
            child: Text(
              '$wickets',
              textAlign: TextAlign.right,
              style: numStyle.copyWith(fontWeight: FontWeight.w900),
            ),
          ),
          Expanded(flex: 3, child: Text(eco, textAlign: TextAlign.right, style: numStyle)),
        ],
      ),
    );
  }

  Widget _liveCreaseCard(InningsState inn) {
    final strikerId = inn.strikerId;
    final nonStrikerId = inn.nonStrikerId;
    final sf = strikerId.isNotEmpty ? inn.batting[strikerId] : null;
    final nsf = nonStrikerId.isNotEmpty ? inn.batting[nonStrikerId] : null;

    final bowlerId = inn.currentBowlerId;
    final bf = bowlerId.isNotEmpty ? inn.bowling[bowlerId] : null;

    final target = inn.target;
    final ballsLeft = (match.oversLimit * inn.ballsPerOver) - inn.legalBalls;
    final needRuns = target > 0 ? (target - inn.totalRuns) : 0;
    final rrr = (ballsLeft > 0 && needRuns > 0)
        ? (needRuns * inn.ballsPerOver / ballsLeft).toStringAsFixed(2)
        : '-';
    final crr = inn.legalBalls > 0
        ? (inn.totalRuns * inn.ballsPerOver / inn.legalBalls).toStringAsFixed(2)
        : '0.00';

    final overNo = inn.legalBalls ~/ inn.ballsPerOver;
    final overEvents = inn.events.where((e) {
      if (e.extraType == 'wide') {
        final bIndex = inn.events.indexOf(e);
        var legalsBefore = 0;
        for (var i = 0; i < bIndex; i++) {
          if (inn.events[i].legalBall) legalsBefore++;
        }
        return (legalsBefore ~/ inn.ballsPerOver) == overNo;
      }
      return (inn.events.where((x) => x.legalBall && inn.events.indexOf(x) < inn.events.indexOf(e)).length ~/ inn.ballsPerOver) == overNo;
    }).toList();

    Widget batterRow(String pid, BatFig? f, bool isStriker) {
      final runs = f?.runs ?? 0;
      final balls = f?.balls ?? 0;
      final fours = f?.fours ?? 0;
      final sixes = f?.sixes ?? 0;
      final sr = balls == 0 ? '-' : (runs * 100 / balls).toStringAsFixed(1);

      return Padding(
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: Row(
          children: [
            Expanded(
              flex: 5,
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      nameOf(pid),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: isStriker ? FontWeight.w900 : FontWeight.w600,
                        color: PitchTheme.onSurface,
                      ),
                    ),
                  ),
                  if (isStriker) ...[
                    const SizedBox(width: 5),
                    const Icon(Icons.sports_cricket, size: 14, color: PitchTheme.secondary),
                  ],
                ],
              ),
            ),
            Expanded(
              flex: 2,
              child: Text(
                '$runs',
                textAlign: TextAlign.right,
                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 13, color: PitchTheme.primary),
              ),
            ),
            Expanded(
              flex: 2,
              child: Text(
                '$balls',
                textAlign: TextAlign.right,
                style: const TextStyle(fontSize: 12, color: PitchTheme.onSurfaceVariant),
              ),
            ),
            Expanded(
              flex: 2,
              child: Text(
                '$fours',
                textAlign: TextAlign.right,
                style: const TextStyle(fontSize: 12, color: PitchTheme.onSurfaceVariant),
              ),
            ),
            Expanded(
              flex: 2,
              child: Text(
                '$sixes',
                textAlign: TextAlign.right,
                style: const TextStyle(fontSize: 12, color: PitchTheme.onSurfaceVariant),
              ),
            ),
            Expanded(
              flex: 3,
              child: Text(
                sr,
                textAlign: TextAlign.right,
                style: const TextStyle(fontSize: 12, color: PitchTheme.onSurfaceVariant),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      decoration: BoxDecoration(
        color: PitchTheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        boxShadow: PitchTheme.cardShadow,
        border: Border.all(color: PitchTheme.secondary.withValues(alpha: 0.35)),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: PitchTheme.primaryContainer,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: const Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.flash_on, size: 13, color: PitchTheme.tertiaryFixed),
                    SizedBox(width: 4),
                    Text(
                      'LIVE CREASE',
                      style: TextStyle(
                        color: PitchTheme.tertiaryFixed,
                        fontSize: 11,
                        fontWeight: FontWeight.w900,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                'CRR: $crr',
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                  color: PitchTheme.outline,
                ),
              ),
            ],
          ),
          if (target > 0) ...[
            const SizedBox(height: 8),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: PitchTheme.secondaryContainer.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'Target $target • Need $needRuns off $ballsLeft balls (RRR: $rrr)',
                style: const TextStyle(
                  color: PitchTheme.onSecondaryContainer,
                  fontWeight: FontWeight.w800,
                  fontSize: 12,
                ),
              ),
            ),
          ],
          const SizedBox(height: 10),
          const Row(
            children: [
              Expanded(
                flex: 5,
                child: Text('BATTER', style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: PitchTheme.outline)),
              ),
              Expanded(
                flex: 2,
                child: Text('R', textAlign: TextAlign.right, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: PitchTheme.outline)),
              ),
              Expanded(
                flex: 2,
                child: Text('B', textAlign: TextAlign.right, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: PitchTheme.outline)),
              ),
              Expanded(
                flex: 2,
                child: Text('4s', textAlign: TextAlign.right, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: PitchTheme.outline)),
              ),
              Expanded(
                flex: 2,
                child: Text('6s', textAlign: TextAlign.right, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: PitchTheme.outline)),
              ),
              Expanded(
                flex: 3,
                child: Text('SR', textAlign: TextAlign.right, style: TextStyle(fontSize: 10.5, fontWeight: FontWeight.w800, color: PitchTheme.outline)),
              ),
            ],
          ),
          const Divider(height: 12, color: PitchTheme.surfaceContainerLow),
          if (strikerId.isNotEmpty) batterRow(strikerId, sf, true),
          if (nonStrikerId.isNotEmpty) batterRow(nonStrikerId, nsf, false),
          if (bowlerId.isNotEmpty) ...[
            const Divider(height: 14, color: PitchTheme.surfaceContainerLow),
            Row(
              children: [
                const Icon(Icons.sports_baseball, size: 14, color: PitchTheme.primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    '${nameOf(bowlerId)}: ${oversText(bf?.legalBalls ?? 0, inn.ballsPerOver)} ov, ${bf?.maidens ?? 0}m, ${bf?.runs ?? 0}r, ${bf?.wickets ?? 0}w',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                      color: PitchTheme.onSurface,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ],
          if (overEvents.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                const Text('This over: ', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w600, color: PitchTheme.outline)),
                for (final e in overEvents)
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                    decoration: BoxDecoration(
                      color: e.isWicket
                          ? PitchTheme.error
                          : (e.batRuns >= 4 && e.extraType == 'none'
                              ? PitchTheme.secondary
                              : PitchTheme.surfaceContainerLow),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      e.display,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: (e.isWicket || (e.batRuns >= 4 && e.extraType == 'none'))
                            ? Colors.white
                            : PitchTheme.onSurface,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _inningsCard(InningsState inn) {
    final batters = inn.batting.entries.where((e) => e.value.batted).toList()
      ..sort((a, b) => b.value.runs.compareTo(a.value.runs));
    final bowlers =
        inn.bowling.entries.where((e) => e.value.legalBalls > 0).toList()
          ..sort((a, b) {
            if (b.value.wickets != a.value.wickets) {
              return b.value.wickets.compareTo(a.value.wickets);
            }
            return a.value.runs.compareTo(b.value.runs);
          });
    return Container(
      decoration: BoxDecoration(
        color: PitchTheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        boxShadow: PitchTheme.cardShadow,
        border: Border.all(color: PitchTheme.surfaceContainerLow),
      ),
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  store.teamName(inn.battingTeamId).toUpperCase(),
                  style: const TextStyle(
                    fontWeight: FontWeight.w900,
                    fontSize: 15,
                    color: PitchTheme.onSurface,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: PitchTheme.primaryContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '${inn.totalRuns}/${inn.wickets} (${oversText(inn.legalBalls, inn.ballsPerOver)})',
                  style: const TextStyle(
                    color: PitchTheme.tertiaryFixed,
                    fontWeight: FontWeight.w900,
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          ),
          const Divider(height: 18, color: PitchTheme.surfaceContainerLow),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final e in batters.take(3))
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2.5),
                        child: Row(
                          children: [
                            Expanded(
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Flexible(
                                    child: Text(
                                      nameOf(e.key),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: PitchTheme.onSurface,
                                        fontWeight: (inn.strikerId == e.key && !e.value.out)
                                            ? FontWeight.w800
                                            : FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  if (inn.strikerId == e.key && !e.value.out && match.status == 'live') ...[
                                    const SizedBox(width: 3),
                                    const Icon(
                                      Icons.sports_cricket,
                                      size: 12,
                                      color: PitchTheme.secondary,
                                    ),
                                  ],
                                ],
                              ),
                            ),
                            Text(
                              '${e.value.runs}${e.value.out ? '' : '*'} (${e.value.balls})',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: PitchTheme.primary,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    for (final e in bowlers.take(3))
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 2.5),
                        child: Row(
                          children: [
                            Expanded(
                              child: Text(
                                nameOf(e.key),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  color: PitchTheme.onSurface,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Text(
                              '${e.value.wickets}-${e.value.runs}',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w800,
                                color: e.value.wickets > 0
                                    ? PitchTheme.error
                                    : PitchTheme.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ---------------- Super Stars tab ----------------

class _SuperStarEntry {
  final String playerId;
  final String name;
  final String teamId;
  final bool isTeamA;
  final double rating;
  final int runs;
  final int balls;
  final int fours;
  final int sixes;
  final int wickets;
  final int bowlRuns;
  final int bowlBalls;

  const _SuperStarEntry({
    required this.playerId,
    required this.name,
    required this.teamId,
    required this.isTeamA,
    required this.rating,
    required this.runs,
    required this.balls,
    required this.fours,
    required this.sixes,
    required this.wickets,
    required this.bowlRuns,
    required this.bowlBalls,
  });
}

class _SuperStarsTab extends StatefulWidget {
  final Store store;
  final Match match;
  const _SuperStarsTab({required this.store, required this.match});

  @override
  State<_SuperStarsTab> createState() => _SuperStarsTabState();
}

class _SuperStarsTabState extends State<_SuperStarsTab> {
  // 0 = All Players, 1 = Team A, 2 = Team B
  int _filter = 0;

  List<_SuperStarEntry> _computeEntries() {
    final store = widget.store;
    final match = widget.match;
    final teamA = store.teamById(match.teamAId);
    final teamB = store.teamById(match.teamBId);

    final runs = <String, int>{};
    final balls = <String, int>{};
    final fours = <String, int>{};
    final sixes = <String, int>{};
    final wkts = <String, int>{};
    final maidens = <String, int>{};
    final bowlRuns = <String, int>{};
    final bowlBalls = <String, int>{};
    final fieldPts = <String, double>{};
    final teamMap = <String, String>{};

    for (final pid in match.xiA) {
      teamMap[pid] = match.teamAId;
    }
    for (final pid in match.xiB) {
      teamMap[pid] = match.teamBId;
    }
    if (teamA != null) {
      for (final p in teamA.players) {
        teamMap.putIfAbsent(p.id, () => match.teamAId);
      }
    }
    if (teamB != null) {
      for (final p in teamB.players) {
        teamMap.putIfAbsent(p.id, () => match.teamBId);
      }
    }

    for (final inn in match.innings) {
      inn.batting.forEach((pid, f) {
        if (!f.batted) return;
        teamMap.putIfAbsent(pid, () => inn.battingTeamId);
        runs[pid] = (runs[pid] ?? 0) + f.runs;
        balls[pid] = (balls[pid] ?? 0) + f.balls;
        fours[pid] = (fours[pid] ?? 0) + f.fours;
        sixes[pid] = (sixes[pid] ?? 0) + f.sixes;
      });
      inn.bowling.forEach((pid, f) {
        if (f.legalBalls == 0 && f.wides == 0 && f.noBalls == 0) return;
        teamMap.putIfAbsent(pid, () => inn.bowlingTeamId);
        wkts[pid] = (wkts[pid] ?? 0) + f.wickets;
        maidens[pid] = (maidens[pid] ?? 0) + f.maidens;
        bowlRuns[pid] = (bowlRuns[pid] ?? 0) + f.runs;
        bowlBalls[pid] = (bowlBalls[pid] ?? 0) + f.legalBalls;
      });
      for (final ev in inn.events) {
        if (ev.isWicket && ev.fielderId.isNotEmpty) {
          fieldPts[ev.fielderId] = (fieldPts[ev.fielderId] ?? 0) + 0.35;
        }
      }
    }

    final allIds = <String>{
      ...runs.keys,
      ...wkts.keys,
      ...fieldPts.keys,
    };

    final entries = <_SuperStarEntry>[];
    for (final pid in allIds) {
      final r = runs[pid] ?? 0;
      final b = balls[pid] ?? 0;
      final f4 = fours[pid] ?? 0;
      final s6 = sixes[pid] ?? 0;
      final w = wkts[pid] ?? 0;
      final m = maidens[pid] ?? 0;
      final br = bowlRuns[pid] ?? 0;
      final bb = bowlBalls[pid] ?? 0;
      final fp = fieldPts[pid] ?? 0.0;

      double pts = 0.4; // Base participation
      pts += r * 0.06 + f4 * 0.12 + s6 * 0.22;
      if (r >= 50) {
        pts += 0.8;
      } else if (r >= 30) {
        pts += 0.4;
      }
      pts += w * 0.95 + m * 0.3;
      if (bb >= 6 && (br * 6 / bb) < 6.0) {
        pts += 0.35;
      }
      pts += fp;
      final clamped = pts.clamp(0.5, 9.9);

      final tid = teamMap[pid] ?? match.teamAId;
      entries.add(_SuperStarEntry(
        playerId: pid,
        name: store.playerName(pid),
        teamId: tid,
        isTeamA: tid == match.teamAId,
        rating: double.parse(clamped.toStringAsFixed(1)),
        runs: r,
        balls: b,
        fours: f4,
        sixes: s6,
        wickets: w,
        bowlRuns: br,
        bowlBalls: bb,
      ));
    }

    entries.sort((a, b) => b.rating.compareTo(a.rating));
    return entries;
  }

  void _showPlayerDetailSheet(_SuperStarEntry e) {
    final teamName = widget.store.teamName(e.teamId);
    showModalBottomSheet(
      context: context,
      backgroundColor: PitchTheme.cardBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  SizedBox(
                    width: 48,
                    height: 48,
                    child: CustomPaint(
                      painter: _JerseyPainter(isTeamA: e.isTeamA),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          e.name,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                            color: PitchTheme.slateHeading,
                          ),
                        ),
                        Text(
                          teamName,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: PitchTheme.slateSubdued,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: const Color(0xFF4CAF50),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          e.rating.toStringAsFixed(1),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: 14,
                          ),
                        ),
                        const SizedBox(width: 4),
                        const Icon(Icons.star, color: Color(0xFFFDE047), size: 15),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  _statBox('Batting', '${e.runs} (${e.balls})'),
                  const SizedBox(width: 8),
                  _statBox('4s / 6s', '${e.fours} / ${e.sixes}'),
                  const SizedBox(width: 8),
                  _statBox('Bowling', '${e.wickets}/${e.bowlRuns} (${e.bowlBalls ~/ 6}.${e.bowlBalls % 6})'),
                ],
              ),
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ProfileScreen(
                          store: widget.store,
                          playerId: e.playerId,
                          playerName: e.name,
                        ),
                      ),
                    );
                  },
                  child: const Text('View Career Profile'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _statBox(String label, String val) {
    return Expanded(
      child: Container(
        padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 8),
        decoration: PitchTheme.subtleSurfaceDecoration(),
        child: Column(
          children: [
            Text(
              label,
              style: const TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: PitchTheme.slateSubdued,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              val,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w900,
                color: PitchTheme.slateHeading,
              ),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ],
        ),
      ),
    );
  }

  void _showRatingInfo() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Super Stars Rating'),
        content: const Text(
          'Players are ranked on a live 0.5–9.9 impact scale based on runs scored, boundaries (4s & 6s), strike milestones, wickets taken, maidens, economy rate, and fielding dismissals.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final allEntries = _computeEntries();
    final filtered = _filter == 0
        ? allEntries
        : allEntries.where((e) => _filter == 1 ? e.isTeamA : !e.isTeamA).toList();

    final teamAName = widget.store.teamName(widget.match.teamAId).toUpperCase();
    final teamBName = widget.store.teamName(widget.match.teamBId).toUpperCase();
    final top5 = filtered.take(5).toList();
    final rest = filtered.length > 5 ? filtered.sublist(5) : <_SuperStarEntry>[];

    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.all(12),
      children: [
        // ── Lush Cricket Pitch Card ──
        ClipRRect(
          borderRadius: BorderRadius.circular(18),
          child: Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [Color(0xFF3E8E35), Color(0xFF286B27)],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
            child: Stack(
              children: [
                Positioned.fill(
                  child: CustomPaint(painter: _CricketFieldPainter()),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 22),
                  child: Column(
                    children: [
                      // Filter Pills Row
                      Row(
                        children: [
                          Expanded(
                            child: _filterPill(
                              label: 'All Players',
                              selected: _filter == 0,
                              accentColor: null,
                              onTap: () => setState(() => _filter = 0),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: _filterPill(
                              label: teamAName,
                              selected: _filter == 1,
                              accentColor: const Color(0xFFDC2626),
                              onTap: () => setState(() => _filter = 1),
                            ),
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: _filterPill(
                              label: teamBName,
                              selected: _filter == 2,
                              accentColor: const Color(0xFF2563EB),
                              onTap: () => setState(() => _filter = 2),
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      Align(
                        alignment: Alignment.centerRight,
                        child: InkWell(
                          onTap: _showRatingInfo,
                          borderRadius: BorderRadius.circular(14),
                          child: Container(
                            padding: const EdgeInsets.all(4),
                            child: Icon(
                              Icons.info_outline,
                              size: 18,
                              color: Colors.white.withValues(alpha: 0.75),
                            ),
                          ),
                        ),
                      ),
                      if (top5.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(vertical: 80),
                          child: Text(
                            'Score a ball to see Super Stars on the pitch.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.9),
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        )
                      else ...[
                        // Rank #1 MVP (Top Center)
                        _jerseyNode(top5[0], isMvp: true),
                        if (top5.length > 1) ...[
                          const SizedBox(height: 22),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              Expanded(child: Center(child: _jerseyNode(top5[1]))),
                              if (top5.length > 2)
                                Expanded(child: Center(child: _jerseyNode(top5[2])))
                              else
                                const Spacer(),
                            ],
                          ),
                        ],
                        if (top5.length > 3) ...[
                          const SizedBox(height: 22),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                            children: [
                              Expanded(child: Center(child: _jerseyNode(top5[3]))),
                              if (top5.length > 4)
                                Expanded(child: Center(child: _jerseyNode(top5[4])))
                              else
                                const Spacer(),
                            ],
                          ),
                        ],
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),

        // ── Remaining Players (#6+) ──
        if (rest.isNotEmpty) ...[
          const SizedBox(height: 14),
          Container(
            decoration: PitchTheme.cardDecoration(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Padding(
                  padding: EdgeInsets.fromLTRB(14, 12, 14, 8),
                  child: Text(
                    'MORE PERFORMERS',
                    style: PitchTheme.sectionHeaderStyle,
                  ),
                ),
                const Divider(height: 1, color: PitchTheme.hairlineBorder),
                for (var i = 0; i < rest.length; i++) ...[
                  ListTile(
                    onTap: () => _showPlayerDetailSheet(rest[i]),
                    leading: SizedBox(
                      width: 34,
                      height: 34,
                      child: CustomPaint(
                        painter: _JerseyPainter(isTeamA: rest[i].isTeamA),
                      ),
                    ),
                    title: Text(
                      '${i + 6}. ${rest[i].name}',
                      style: const TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 13.5,
                        color: PitchTheme.slateHeading,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                    subtitle: Text(
                      '${rest[i].runs} (${rest[i].balls})  •  ${rest[i].wickets}/${rest[i].bowlRuns}',
                      style: const TextStyle(
                        fontSize: 11.5,
                        color: PitchTheme.slateSubdued,
                      ),
                    ),
                    trailing: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: PitchTheme.sportsEmeraldLight,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        rest[i].rating.toStringAsFixed(1),
                        style: const TextStyle(
                          color: PitchTheme.sportsEmerald,
                          fontWeight: FontWeight.w900,
                          fontSize: 12.5,
                        ),
                      ),
                    ),
                  ),
                  if (i < rest.length - 1)
                    const Divider(height: 1, color: PitchTheme.hairlineBorder),
                ],
              ],
            ),
          ),
        ],
        const SizedBox(height: 20),
      ],
    );
  }

  Widget _filterPill({
    required String label,
    required bool selected,
    required Color? accentColor,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        height: 34,
        decoration: BoxDecoration(
          color: selected
              ? const Color(0xFFB7E1A1)
              : const Color(0xFF1F4E22).withValues(alpha: 0.78),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: selected
                ? Colors.white.withValues(alpha: 0.7)
                : Colors.white.withValues(alpha: 0.2),
            width: 1,
          ),
        ),
        child: Row(
          children: [
            if (accentColor != null)
              Container(
                width: 6,
                height: double.infinity,
                decoration: BoxDecoration(
                  color: accentColor,
                  borderRadius: const BorderRadius.horizontal(left: Radius.circular(7)),
                ),
              ),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6),
                child: Text(
                  label,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: selected ? const Color(0xFF0F2E12) : Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _jerseyNode(_SuperStarEntry e, {bool isMvp = false}) {
    return InkWell(
      onTap: () => _showPlayerDetailSheet(e),
      borderRadius: BorderRadius.circular(12),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SizedBox(
            width: 96,
            height: 70,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                Positioned(
                  bottom: 0,
                  child: SizedBox(
                    width: 66,
                    height: 62,
                    child: CustomPaint(
                      painter: _JerseyPainter(isTeamA: e.isTeamA),
                    ),
                  ),
                ),
                Positioned(
                  top: 0,
                  left: 2,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: const Color(0xFF53B847),
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.25),
                          blurRadius: 4,
                          offset: const Offset(0, 1.5),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          e.rating.toStringAsFixed(1),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: 12.5,
                          ),
                        ),
                        if (isMvp) ...[
                          const SizedBox(width: 3),
                          const Icon(Icons.star, color: Color(0xFFFACC15), size: 13),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Container(
            constraints: const BoxConstraints(minWidth: 82, maxWidth: 120),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.14),
              borderRadius: BorderRadius.circular(6),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.22),
                width: 0.8,
              ),
            ),
            child: Text(
              e.name,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Draws the mowed grass stripes, 30-yard oval ring, and center cricket pitch
class _CricketFieldPainter extends CustomPainter {
  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Subtle horizontal mowed turf bands
    final stripePaint = Paint()..color = Colors.white.withValues(alpha: 0.035);
    const stripeCount = 14;
    final stripeH = h / stripeCount;
    for (var i = 0; i < stripeCount; i += 2) {
      canvas.drawRect(Rect.fromLTWH(0, i * stripeH, w, stripeH), stripePaint);
    }

    final linePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.22)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;

    // Outer stadium oval
    final outerRect = Rect.fromLTWH(w * 0.06, h * 0.09, w * 0.88, h * 0.86);
    canvas.drawRRect(
      RRect.fromRectAndRadius(outerRect, Radius.circular(w * 0.42)),
      linePaint,
    );

    // Inner 30-yard oval
    final innerRect = Rect.fromLTWH(w * 0.16, h * 0.19, w * 0.68, h * 0.66);
    canvas.drawRRect(
      RRect.fromRectAndRadius(innerRect, Radius.circular(w * 0.32)),
      linePaint,
    );

    // Center cricket pitch rectangle
    final pitchRect = Rect.fromCenter(
      center: Offset(w * 0.5, h * 0.53),
      width: w * 0.18,
      height: h * 0.24,
    );
    canvas.drawRect(
      pitchRect,
      Paint()..color = const Color(0xFFD6C99E).withValues(alpha: 0.24),
    );
    canvas.drawRect(pitchRect, linePaint);

    // Batting creases
    canvas.drawLine(
      Offset(pitchRect.left - 6, pitchRect.top + pitchRect.height * 0.16),
      Offset(pitchRect.right + 6, pitchRect.top + pitchRect.height * 0.16),
      linePaint,
    );
    canvas.drawLine(
      Offset(pitchRect.left - 6, pitchRect.bottom - pitchRect.height * 0.16),
      Offset(pitchRect.right + 6, pitchRect.bottom - pitchRect.height * 0.16),
      linePaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Draws a crisp cricket jersey silhouette (Red for Team A, Blue for Team B)
class _JerseyPainter extends CustomPainter {
  final bool isTeamA;
  const _JerseyPainter({required this.isTeamA});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final body = Path()
      ..moveTo(w * 0.34, h * 0.06)
      ..quadraticBezierTo(w * 0.50, h * 0.17, w * 0.66, h * 0.06)
      ..lineTo(w * 0.80, h * 0.13)
      ..lineTo(w * 0.96, h * 0.38)
      ..lineTo(w * 0.80, h * 0.47)
      ..lineTo(w * 0.74, h * 0.36)
      ..lineTo(w * 0.74, h * 0.94)
      ..lineTo(w * 0.26, h * 0.94)
      ..lineTo(w * 0.26, h * 0.36)
      ..lineTo(w * 0.20, h * 0.47)
      ..lineTo(w * 0.04, h * 0.38)
      ..lineTo(w * 0.20, h * 0.13)
      ..close();

    canvas.drawShadow(body, Colors.black.withValues(alpha: 0.4), 4, true);

    final colors = isTeamA
        ? const [Color(0xFFDC2626), Color(0xFF7F1D1D)]
        : const [Color(0xFF2563EB), Color(0xFF1E3A8A)];

    final fillPaint = Paint()
      ..shader = LinearGradient(
        colors: colors,
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
      ).createShader(Rect.fromLTWH(0, 0, w, h));
    canvas.drawPath(body, fillPaint);

    // Subtle vertical athletic stripes on torso
    canvas.save();
    canvas.clipPath(body);
    final stripe = Paint()..color = Colors.white.withValues(alpha: 0.08);
    for (var x = 0.34; x <= 0.66; x += 0.08) {
      canvas.drawRect(Rect.fromLTWH(w * x, h * 0.22, w * 0.025, h * 0.72), stripe);
    }
    canvas.restore();

    // Collar trim
    final collar = Paint()
      ..color = Colors.white.withValues(alpha: 0.35)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    canvas.drawPath(
      Path()
        ..moveTo(w * 0.34, h * 0.06)
        ..quadraticBezierTo(w * 0.50, h * 0.18, w * 0.66, h * 0.06),
      collar,
    );
  }

  @override
  bool shouldRepaint(covariant _JerseyPainter oldDelegate) =>
      oldDelegate.isTeamA != isTeamA;
}

// ---------------- Balls tab (commentary) ----------------

class _BallsTab extends StatefulWidget {
  final Store store;
  final Match match;
  final bool isScorer;
  const _BallsTab({
    required this.store,
    required this.match,
    this.isScorer = true,
  });

  @override
  State<_BallsTab> createState() => _BallsTabState();
}

class _BallsTabState extends State<_BallsTab> {
  int inningsIdx = 0;
  int? overIdx;

  Store get store => widget.store;
  Match get match => widget.match;
  String nameOf(String id) => store.playerName(id);

  @override
  Widget build(BuildContext context) {
    if (match.innings.isEmpty) {
      return const Center(
        child: Text(
          'No balls recorded yet.',
          style: TextStyle(color: PitchTheme.outline),
        ),
      );
    }
    if (inningsIdx >= match.innings.length) inningsIdx = 0;
    final inn = match.innings[inningsIdx];
    final bpo = inn.ballsPerOver;
    final totalOvers = inn.legalBalls == 0
        ? 0
        : ((inn.legalBalls - 1) ~/ bpo) + 1;
    final selOver =
        (overIdx == null || overIdx! >= totalOvers || overIdx! < 0)
            ? totalOvers - 1
            : overIdx!;

    var legalBefore = 0;
    final numbered = <_NumberedBall>[];
    for (final e in inn.events) {
      final overNo = legalBefore ~/ bpo;
      final ballNo = legalBefore % bpo + 1;
      numbered.add(_NumberedBall(e, overNo, ballNo));
      if (e.legalBall) legalBefore++;
    }
    final overEvents = numbered.where((n) => n.overNo == selOver).toList();

    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        if (match.innings.length > 1)
          SegmentedButton<int>(
            segments: [
              for (var i = 0; i < match.innings.length; i++)
                ButtonSegment(
                  value: i,
                  label: Text('${i + 1}${i == 0 ? 'st' : 'nd'} Innings'),
                ),
            ],
            selected: {inningsIdx},
            onSelectionChanged: (s) => setState(() {
              inningsIdx = s.first;
              overIdx = null;
            }),
            style: ButtonStyle(
              backgroundColor: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.selected)) {
                  return PitchTheme.primaryContainer;
                }
                return PitchTheme.surfaceContainerLowest;
              }),
              foregroundColor: WidgetStateProperty.resolveWith((states) {
                if (states.contains(WidgetState.selected)) {
                  return PitchTheme.tertiaryFixed;
                }
                return PitchTheme.onSurface;
              }),
            ),
          )
        else
          Text(
            'Innings 1 - ${store.teamName(inn.battingTeamId)}',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: PitchTheme.onSurface,
            ),
          ),
        const SizedBox(height: 12),
        if (totalOvers > 0)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: PitchTheme.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(16),
              boxShadow: PitchTheme.cardShadow,
              border: Border.all(color: PitchTheme.surfaceContainerLow),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Text(
                      'Over',
                      style: TextStyle(
                        color: PitchTheme.outline,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: PitchTheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<int>(
                          value: selOver,
                          dropdownColor: PitchTheme.surfaceContainerLowest,
                          style: const TextStyle(
                            color: PitchTheme.onSurface,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                          items: [
                            for (var o = 0; o < totalOvers; o++)
                              DropdownMenuItem(
                                value: o,
                                child: Text('Over $o'),
                              ),
                          ],
                          onChanged: (v) => setState(() => overIdx = v),
                        ),
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: PitchTheme.primaryContainer,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '${inn.totalRuns}/${inn.wickets} (${oversText(inn.legalBalls, bpo)})',
                        style: const TextStyle(
                          color: PitchTheme.tertiaryFixed,
                          fontWeight: FontWeight.w900,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [for (final n in overEvents) _ballChip(n.event)],
                ),
              ],
            ),
          ),
        const SizedBox(height: 10),
        if (widget.isScorer)
          const Text(
            'Tap a ball to edit or delete it (later balls are replayed).',
            style: TextStyle(color: PitchTheme.outline, fontSize: 11),
          )
        else
          const Text(
            'Ball-by-ball commentary and timeline feed.',
            style: TextStyle(color: PitchTheme.outline, fontSize: 11),
          ),
        const SizedBox(height: 12),
        const Text(
          'Commentary',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: PitchTheme.primary,
          ),
        ),
        const SizedBox(height: 8),
        for (final (idx, n) in numbered.indexed.toList().reversed)
          _commentaryRow(n, idx, inningsIdx),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _ballChip(BallEvent e) {
    final bool outlined = e.extraType == 'wide' || e.extraType == 'noBall';
    final Color fill;
    final Color textColor;
    if (e.isWicket) {
      fill = PitchTheme.error;
      textColor = Colors.white;
    } else if (outlined) {
      fill = Colors.transparent;
      textColor = PitchTheme.secondary;
    } else if (e.batRuns == 6) {
      fill = PitchTheme.primary;
      textColor = Colors.white;
    } else if (e.batRuns == 4) {
      fill = PitchTheme.secondary;
      textColor = Colors.white;
    } else {
      fill = PitchTheme.surfaceContainerLow;
      textColor = PitchTheme.onSurface;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(12),
        border: outlined ? Border.all(color: PitchTheme.secondary) : null,
      ),
      child: Text(
        e.display,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w800,
          color: textColor,
        ),
      ),
    );
  }

  Widget _commentaryRow(_NumberedBall n, int eventIdx, int innIdx) {
    final e = n.event;
    return InkWell(
      onTap: widget.isScorer ? () => _editBall(innIdx, eventIdx) : null,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 38,
              child: Text(
                '${n.overNo}.${n.ballNo}',
                style: const TextStyle(
                  color: PitchTheme.outline,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            _ballChip(e),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${_first(nameOf(e.bowlerId))} to ${_first(nameOf(e.strikerId))}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                      color: PitchTheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _commentaryText(e),
                    style: const TextStyle(
                      color: PitchTheme.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            if (widget.isScorer)
              const Icon(
                Icons.edit_outlined,
                size: 16,
                color: PitchTheme.outlineVariant,
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _editBall(int innIdx, int eventIdx) async {
    final inn = match.innings[innIdx];
    if (eventIdx < 0 || eventIdx >= inn.events.length) return;
    final result = await showDialog<_BallEditResult>(
      context: context,
      builder: (_) => _BallEditDialog(
        inn: inn,
        event: inn.events[eventIdx],
        nameOf: nameOf,
      ),
    );
    if (result == null || !mounted) return;
    final edited = List.of(inn.events);
    if (result.delete) {
      edited.removeAt(eventIdx);
    } else {
      edited[eventIdx] = result.event;
    }
    final replayed = replayInningsBalls(inn, edited);
    if (replayed == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'This edit cannot be replayed (it breaks the recorded '
            'balls) — nothing was changed.',
          ),
        ),
      );
      return;
    }
    if (match.status == 'completed' && !replayed.isComplete) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'This edit would reopen a completed innings — refused. '
            'Nothing was changed.',
          ),
        ),
      );
      return;
    }
    final origResult = match.resultText.isNotEmpty
        ? match.resultText
        : computeResult(match, store.teamName);
    final origWinner = _winnerOf(origResult);
    final origTarget2 =
        match.innings.length > 1 ? match.innings[1].target : 0;
    final origResultText = match.resultText;
    match.innings[innIdx] = replayed;
    if (innIdx == 0 && match.innings.length > 1) {
      if (origTarget2 == inn.totalRuns + 1 || origTarget2 == 0) {
        match.innings[1].target = replayed.totalRuns + 1;
      }
    }
    final newResult = computeResult(match, store.teamName);
    final newWinner = _winnerOf(newResult);
    if (match.status == 'completed' &&
        origWinner != null &&
        newWinner != null &&
        origWinner != newWinner) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          backgroundColor: PitchTheme.surfaceContainerLowest,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Text(
            'Change match winner?',
            style: TextStyle(
              color: PitchTheme.onSurface,
              fontWeight: FontWeight.w800,
            ),
          ),
          content: Text(
            'This edit changes the match winner from '
            '${store.teamName(origWinner)} to ${store.teamName(newWinner)}.\n\n'
            'Do you want to confirm this scorebook correction? '
            'Tournament standings and playoffs will be updated.',
            style: const TextStyle(color: PitchTheme.onSurfaceVariant),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel', style: TextStyle(color: PitchTheme.outline)),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: PitchTheme.primary,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Confirm change'),
            ),
          ],
        ),
      );
      if (confirm != true) {
        match.innings[innIdx] = inn;
        if (innIdx == 0 && match.innings.length > 1) {
          match.innings[1].target = origTarget2;
        }
        return;
      }
    }
    if (match.status == 'completed') match.resultText = newResult;
    final saved = await store.persistMatchesOnly();
    if (!saved) {
      match.innings[innIdx] = inn;
      if (innIdx == 0 && match.innings.length > 1) {
        match.innings[1].target = origTarget2;
      }
      match.resultText = origResultText;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Ball edit could not be saved — try again.'),
        ),
      );
      return;
    }
    if (mounted) setState(() {});
  }

  String? _winnerOf(String result) {
    if (result.contains(' won by ')) {
      return result.split(' won by ').first.trim();
    }
    final lower = result.toLowerCase();
    if (lower.contains('tied') || lower == 'tie') return 'tie';
    return null;
  }

  String _first(String name) => name.split(' ').first;

  String _commentaryText(BallEvent e) {
    final batter = _first(nameOf(e.strikerId));
    if (e.isWicket) {
      String tail;
      switch (e.wicketType) {
        case 'bowled':
          tail = 'Bowled him! $batter departs.';
          break;
        case 'caught':
          tail = 'Caught! ${_first(nameOf(e.fielderId))} takes it.';
          break;
        case 'lbw':
          tail = 'LBW! Big appeal and the finger goes up.';
          break;
        case 'stumped':
          tail = 'Stumped! Beaten in the flight.';
          break;
        case 'runOut':
          tail = 'Run out! Sharp work in the field.';
          break;
        case 'hitWicket':
          tail = 'Hit wicket! Unlucky for $batter.';
          break;
        default:
          tail = 'Wicket falls.';
      }
      if (e.batRuns > 0) tail += ' ${e.batRuns} run(s) completed.';
      return tail;
    }
    switch (e.extraType) {
      case 'wide':
        return e.extraRuns > 0
            ? 'Wide, plus ${e.extraRuns} extra.'
            : 'Wide ball.';
      case 'noBall':
        return e.batRuns > 0
            ? 'No ball, ${e.batRuns} off the bat.'
            : 'No ball.';
      case 'bye':
        return '${e.batRuns} bye(s).';
      case 'legBye':
        return '${e.batRuns} leg bye(s).';
    }
    switch (e.batRuns) {
      case 6:
        return "Huge. It's a six!";
      case 4:
        return 'Cracked away for four.';
      case 0:
        return 'Dot ball.';
      case 1:
        return 'One run.';
      case 2:
        return 'Two runs.';
      case 3:
        return 'Three runs.';
      default:
        return '${e.batRuns} runs.';
    }
  }
}

class _BallEditResult {
  final BallEvent event;
  final bool delete;
  const _BallEditResult({required this.event, this.delete = false});
}

class _BallEditDialog extends StatefulWidget {
  final InningsState inn;
  final BallEvent event;
  final String Function(String) nameOf;
  const _BallEditDialog({
    required this.inn,
    required this.event,
    required this.nameOf,
  });

  @override
  State<_BallEditDialog> createState() => _BallEditDialogState();
}

class _BallEditDialogState extends State<_BallEditDialog> {
  static const _extraLabels = {
    'none': 'No extra',
    'wide': 'Wide',
    'noBall': 'No ball',
    'bye': 'Bye',
    'legBye': 'Leg bye',
  };
  static const _wicketLabels = {
    'bowled': 'Bowled',
    'caught': 'Caught',
    'lbw': 'LBW',
    'stumped': 'Stumped',
    'hitWicket': 'Hit wicket',
    'runOut': 'Run out',
    'mankad': 'Mankad',
    'retiredOut': 'Retired out',
    'obstructing': 'Obstructing',
    'hitTwice': 'Hit twice',
    'timedOut': 'Timed out',
  };

  static List<String> _allowedWickets(String extraType) {
    switch (extraType) {
      case 'noBall':
        return ['runOut', 'retiredOut', 'obstructing'];
      case 'wide':
        return ['stumped', 'runOut'];
      case 'bye':
      case 'legBye':
        return ['runOut'];
      default:
        return [
          'bowled',
          'caught',
          'lbw',
          'stumped',
          'hitWicket',
          'runOut',
          'mankad',
          'retiredOut',
          'obstructing',
          'hitTwice',
          'timedOut',
        ];
    }
  }

  late String _extraType;
  late TextEditingController _runs;
  late String _wicketType;
  late String _outPlayerId;
  late String _fielderId;

  @override
  void initState() {
    super.initState();
    final e = widget.event;
    _extraType = e.extraType;
    _runs = TextEditingController(
      text: '${_extraType == 'wide' ? e.extraRuns : e.batRuns}',
    );
    _wicketType = e.isWicket ? e.wicketType : '';
    _outPlayerId = e.outPlayerId.isNotEmpty ? e.outPlayerId : e.strikerId;
    _fielderId = e.fielderId.isNotEmpty ? e.fielderId : e.bowlerId;
  }

  @override
  void dispose() {
    _runs.dispose();
    super.dispose();
  }

  bool get _hasWicket => _wicketType.isNotEmpty;

  void _onExtraChanged(String? v) {
    if (v == null) return;
    setState(() {
      _extraType = v == 'none' ? '' : v;
      if (_hasWicket && !_allowedWickets(_extraType).contains(_wicketType)) {
        _wicketType = '';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final inn = widget.inn;
    final runsLabel = _extraType == 'wide'
        ? 'Extra runs (beyond wide penalty)'
        : _extraType == 'noBall'
            ? 'Runs off bat'
            : _extraType == 'bye' || _extraType == 'legBye'
                ? 'Bye runs'
                : 'Runs';
    return AlertDialog(
      backgroundColor: PitchTheme.surfaceContainerLowest,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Text(
        'Edit ball',
        style: TextStyle(
          color: PitchTheme.onSurface,
          fontWeight: FontWeight.w800,
        ),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Extra',
                style: TextStyle(
                  color: PitchTheme.outline,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: PitchTheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(8),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _extraType.isEmpty ? 'none' : _extraType,
                  isExpanded: true,
                  dropdownColor: PitchTheme.surfaceContainerLowest,
                  style: const TextStyle(
                    color: PitchTheme.onSurface,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                  items: _extraLabels.entries
                      .map((e) => DropdownMenuItem(
                            value: e.key,
                            child: Text(e.value),
                          ))
                      .toList(),
                  onChanged: _onExtraChanged,
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _runs,
              decoration: InputDecoration(
                labelText: runsLabel,
                labelStyle: const TextStyle(color: PitchTheme.outline),
                filled: true,
                fillColor: PitchTheme.surfaceContainerLow,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
              ),
              keyboardType: TextInputType.number,
            ),
            const SizedBox(height: 12),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Wicket',
                style: TextStyle(
                  color: PitchTheme.outline,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: PitchTheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(8),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _wicketType,
                  isExpanded: true,
                  dropdownColor: PitchTheme.surfaceContainerLowest,
                  style: const TextStyle(
                    color: PitchTheme.onSurface,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: '',
                      child: Text('No wicket'),
                    ),
                    ..._allowedWickets(_extraType).map((w) => DropdownMenuItem(
                          value: w,
                          child: Text(_wicketLabels[w] ?? w),
                        )),
                  ],
                  onChanged: (v) => setState(() => _wicketType = v ?? ''),
                ),
              ),
            ),
            if (_hasWicket) ...[
              const SizedBox(height: 12),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Who is out?',
                  style: TextStyle(
                    color: PitchTheme.outline,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: PitchTheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: inn.battingXI.contains(_outPlayerId)
                        ? _outPlayerId
                        : null,
                    hint: const Text('Select player'),
                    isExpanded: true,
                    dropdownColor: PitchTheme.surfaceContainerLowest,
                    style: const TextStyle(
                      color: PitchTheme.onSurface,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                    items: inn.battingXI
                        .map((id) => DropdownMenuItem(
                              value: id,
                              child: Text(widget.nameOf(id)),
                            ))
                        .toList(),
                    onChanged: (v) =>
                        setState(() => _outPlayerId = v ?? _outPlayerId),
                  ),
                ),
              ),
              if (_wicketType != 'mankad') ...[
                const SizedBox(height: 12),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Fielder',
                    style: TextStyle(
                      color: PitchTheme.outline,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: PitchTheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: inn.bowlingXI.contains(_fielderId)
                          ? _fielderId
                          : null,
                      hint: const Text('Select player'),
                      isExpanded: true,
                      dropdownColor: PitchTheme.surfaceContainerLowest,
                      style: const TextStyle(
                        color: PitchTheme.onSurface,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                      items: inn.bowlingXI
                          .map((id) => DropdownMenuItem(
                                value: id,
                                child: Text(widget.nameOf(id)),
                              ))
                          .toList(),
                      onChanged: (v) =>
                          setState(() => _fielderId = v ?? _fielderId),
                    ),
                  ),
                ),
              ],
            ],
            const SizedBox(height: 12),
            const Text(
              'Later balls are replayed from their recorded context, '
              'so totals, figures and fall of wickets follow this edit.',
              style: TextStyle(color: PitchTheme.outline, fontSize: 11),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () async {
            final confirm = await showDialog<bool>(
              context: context,
              builder: (_) => AlertDialog(
                backgroundColor: PitchTheme.surfaceContainerLowest,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                title: const Text(
                  'Delete ball?',
                  style: TextStyle(
                    color: PitchTheme.onSurface,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                content: const Text(
                  'This ball is removed and later balls are replayed. '
                  'This cannot be undone.',
                  style: TextStyle(color: PitchTheme.onSurfaceVariant),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(color: PitchTheme.outline),
                    ),
                  ),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: PitchTheme.error,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('Delete'),
                  ),
                ],
              ),
            );
            if (confirm == true && context.mounted) {
              Navigator.pop(
                context,
                _BallEditResult(event: widget.event, delete: true),
              );
            }
          },
          child: const Text(
            'Delete ball',
            style: TextStyle(color: PitchTheme.error, fontWeight: FontWeight.w700),
          ),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text(
            'Cancel',
            style: TextStyle(color: PitchTheme.outline, fontWeight: FontWeight.w600),
          ),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: PitchTheme.primary,
            foregroundColor: Colors.white,
          ),
          onPressed: () {
            final runs = int.tryParse(_runs.text.trim()) ?? 0;
            final e = widget.event;
            Navigator.pop(
              context,
              _BallEditResult(
                event: BallEvent(
                  strikerId: e.strikerId,
                  nonStrikerId: e.nonStrikerId,
                  bowlerId: e.bowlerId,
                  extraType: _extraType,
                  batRuns: _extraType == 'wide' ? 0 : runs,
                  extraRuns: _extraType == 'wide' ? runs : 0,
                  isWicket: _hasWicket,
                  wicketType: _wicketType,
                  outPlayerId: _hasWicket ? _outPlayerId : '',
                  fielderId: _hasWicket ? _fielderId : '',
                  zone: e.zone,
                  shotX: e.shotX,
                  shotY: e.shotY,
                  totalRuns: 0,
                  legalBall: false,
                ),
              ),
            );
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _NumberedBall {
  final BallEvent event;
  final int overNo;
  final int ballNo;
  _NumberedBall(this.event, this.overNo, this.ballNo);
}

// ---------------- Info tab ----------------

class _InfoTab extends StatefulWidget {
  final Store store;
  final Match match;
  const _InfoTab({required this.store, required this.match});

  @override
  State<_InfoTab> createState() => _InfoTabState();
}

class _InfoTabState extends State<_InfoTab> {
  int section = 0;

  Store get store => widget.store;
  Match get match => widget.match;
  String nameOf(String id) => store.playerName(id);

  @override
  Widget build(BuildContext context) {
    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        SegmentedButton<int>(
          segments: const [
            ButtonSegment(value: 0, label: Text('INFO')),
            ButtonSegment(value: 1, label: Text('SQUAD')),
            ButtonSegment(value: 2, label: Text('COMPARE')),
            ButtonSegment(value: 3, label: Text('H2H')),
          ],
          selected: {section},
          onSelectionChanged: (s) => setState(() => section = s.first),
          style: ButtonStyle(
            visualDensity: VisualDensity.compact,
            backgroundColor: WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.selected)) {
                return PitchTheme.primaryContainer;
              }
              return PitchTheme.surfaceContainerLowest;
            }),
            foregroundColor: WidgetStateProperty.resolveWith((states) {
              if (states.contains(WidgetState.selected)) {
                return PitchTheme.tertiaryFixed;
              }
              return PitchTheme.onSurface;
            }),
            textStyle: const WidgetStatePropertyAll(
              TextStyle(fontSize: 11, fontWeight: FontWeight.w800),
            ),
          ),
        ),
        const SizedBox(height: 14),
        if (section == 0) _infoSection(),
        if (section == 1) _squadSection(),
        if (section == 2) _compareSection(),
        if (section == 3) _h2hSection(),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _row(String k, String v) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 7),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: 120,
          child: Text(
            k,
            style: const TextStyle(
              color: PitchTheme.outline,
              fontSize: 13,
              fontWeight: FontWeight.w500,
            ),
          ),
        ),
        Expanded(
          child: Text(
            v,
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              fontSize: 13,
              color: PitchTheme.onSurface,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _infoSection() {
    final tid = match.tournamentId;
    final tname = tid == null
        ? 'Friendly'
        : (store.tournamentById(tid)?.name ?? 'Friendly');
    final perSide = match.xiA.length >= match.xiB.length
        ? match.xiA.length
        : match.xiB.length;
    return Container(
      decoration: BoxDecoration(
        color: PitchTheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        boxShadow: PitchTheme.cardShadow,
        border: Border.all(color: PitchTheme.surfaceContainerLow),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _row('Tournament', tname),
          const Divider(height: 1, color: PitchTheme.surfaceContainerLow),
          if (match.matchTitle.isNotEmpty) ...[
            _row('Match Title', match.matchTitle),
            const Divider(height: 1, color: PitchTheme.surfaceContainerLow),
          ],
          _row('Format', 'T${match.oversLimit}'),
          const Divider(height: 1, color: PitchTheme.surfaceContainerLow),
          _row('Ball Type', match.ballType),
          const Divider(height: 1, color: PitchTheme.surfaceContainerLow),
          if (match.season.isNotEmpty) ...[
            _row('Season', match.season),
            const Divider(height: 1, color: PitchTheme.surfaceContainerLow),
          ],
          _row('Playing', '$perSide Per Side'),
          const Divider(height: 1, color: PitchTheme.surfaceContainerLow),
          _row('Overs', '${match.oversLimit}'),
          const Divider(height: 1, color: PitchTheme.surfaceContainerLow),
          if (match.venue.isNotEmpty) ...[
            _row('Venue', match.venue),
            const Divider(height: 1, color: PitchTheme.surfaceContainerLow),
          ],
          if (match.dateIso.isNotEmpty) ...[
            _row('Date', match.dateIso),
            const Divider(height: 1, color: PitchTheme.surfaceContainerLow),
          ],
          _row('Toss Won By', store.teamName(match.tossWinnerId)),
          const Divider(height: 1, color: PitchTheme.surfaceContainerLow),
          _row(
            'Chose to',
            match.tossDecision == 'bat' ? 'Bat first' : 'Bowl first',
          ),
        ],
      ),
    );
  }

  Widget _squadSection() {
    Widget teamXi(String label, List<String> xi) => Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            fontWeight: FontWeight.w800,
            color: PitchTheme.primary,
            fontSize: 15,
          ),
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: PitchTheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(16),
            boxShadow: PitchTheme.cardShadow,
            border: Border.all(color: PitchTheme.surfaceContainerLow),
          ),
          child: Column(
            children: [
              for (var i = 0; i < xi.length; i++)
                ListTile(
                  dense: true,
                  leading: CircleAvatar(
                    radius: 13,
                    backgroundColor: PitchTheme.surfaceContainerLow,
                    child: Text(
                      '${i + 1}',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w800,
                        color: PitchTheme.primary,
                      ),
                    ),
                  ),
                  title: Text(
                    nameOf(xi[i]),
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      color: PitchTheme.onSurface,
                      fontSize: 13,
                    ),
                  ),
                ),
            ],
          ),
        ),
        const SizedBox(height: 16),
      ],
    );
    return Column(
      children: [
        teamXi(store.teamName(match.teamAId), match.xiA),
        teamXi(store.teamName(match.teamBId), match.xiB),
      ],
    );
  }

  Widget _compareSection() {
    final stats = computeTeamStats(store.matches);
    final a = stats[match.teamAId];
    final b = stats[match.teamBId];
    Widget row(String label, String va, String vb) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              va,
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                color: PitchTheme.onSurface,
                fontSize: 13,
              ),
            ),
          ),
          Expanded(
            child: Text(
              label,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: PitchTheme.outline,
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Expanded(
            child: Text(
              vb,
              style: const TextStyle(
                fontWeight: FontWeight.w800,
                color: PitchTheme.onSurface,
                fontSize: 13,
              ),
            ),
          ),
        ],
      ),
    );
    return Container(
      decoration: BoxDecoration(
        color: PitchTheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        boxShadow: PitchTheme.cardShadow,
        border: Border.all(color: PitchTheme.surfaceContainerLow),
      ),
      padding: const EdgeInsets.all(16),
      child: Column(
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  store.teamName(match.teamAId),
                  textAlign: TextAlign.right,
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: PitchTheme.primary,
                    fontSize: 14,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              const Text(
                'vs',
                style: TextStyle(
                  color: PitchTheme.outline,
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  store.teamName(match.teamBId),
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: PitchTheme.primary,
                    fontSize: 14,
                  ),
                ),
              ),
            ],
          ),
          const Divider(height: 20, color: PitchTheme.surfaceContainerLow),
          row('Played', '${a?.played ?? 0}', '${b?.played ?? 0}'),
          row('Won', '${a?.won ?? 0}', '${b?.won ?? 0}'),
          row('Lost', '${a?.lost ?? 0}', '${b?.lost ?? 0}'),
          row(
            'Win %',
            '${(a?.winPct ?? 0).toStringAsFixed(0)}%',
            '${(b?.winPct ?? 0).toStringAsFixed(0)}%',
          ),
          row(
            'Bat-first wins',
            '${a?.wonBattingFirst ?? 0}/${a?.battedFirst ?? 0}',
            '${b?.wonBattingFirst ?? 0}/${b?.battedFirst ?? 0}',
          ),
          row(
            'Chase wins',
            '${a?.wonChasing ?? 0}/${a?.chased ?? 0}',
            '${b?.wonChasing ?? 0}/${b?.chased ?? 0}',
          ),
          row('Toss won', '${a?.tossWon ?? 0}', '${b?.tossWon ?? 0}'),
        ],
      ),
    );
  }

  Widget _h2hSection() {
    final h = headToHead(store.matches, match.teamAId, match.teamBId);
    return Container(
      decoration: BoxDecoration(
        color: PitchTheme.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(16),
        boxShadow: PitchTheme.cardShadow,
        border: Border.all(color: PitchTheme.surfaceContainerLow),
      ),
      padding: const EdgeInsets.all(18),
      child: Column(
        children: [
          Text(
            'Total Played: ${h.played}',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w900,
              color: PitchTheme.onSurface,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            '${store.teamName(match.teamAId)} wins: ${h.aWins}',
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: PitchTheme.primary,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            '${store.teamName(match.teamBId)} wins: ${h.bWins}',
            style: const TextStyle(
              fontWeight: FontWeight.w700,
              color: PitchTheme.secondary,
              fontSize: 14,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Tied: ${h.tied}  •  No result: ${h.noResult}',
            style: const TextStyle(color: PitchTheme.outline, fontSize: 12),
          ),
        ],
      ),
    );
  }
}

// ---------------- Wagon wheel (per-batter picker) ----------------

class _WagonForInnings extends StatefulWidget {
  final InningsState inn;
  final String Function(String) nameOf;
  const _WagonForInnings({required this.inn, required this.nameOf});

  @override
  State<_WagonForInnings> createState() => _WagonForInningsState();
}

class _WagonForInningsState extends State<_WagonForInnings> {
  String? batterId;
  static const _wholeTeam = '__whole_team__';

  @override
  Widget build(BuildContext context) {
    final batters = widget.inn.batting.entries
        .where((e) => e.value.batted)
        .map((e) => e.key)
        .toList();
    batterId ??= batters.isNotEmpty ? batters.first : null;
    if (batterId == null) {
      return const Text(
        'No batting data.',
        style: TextStyle(color: PitchTheme.outline),
      );
    }
    if (batterId != _wholeTeam && !batters.contains(batterId)) {
      batterId = batters.first;
    }
    final isWholeTeam = batterId == _wholeTeam;
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            color: PitchTheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(10),
          ),
          child: DropdownButtonHideUnderline(
            child: DropdownButton<String>(
              value: batterId,
              isExpanded: true,
              dropdownColor: PitchTheme.surfaceContainerLowest,
              style: const TextStyle(
                color: PitchTheme.onSurface,
                fontWeight: FontWeight.w700,
                fontSize: 13,
              ),
              items: [
                const DropdownMenuItem(
                  value: _wholeTeam,
                  child: Text('Whole Team (Poori Team)'),
                ),
                ...batters.map(
                  (id) => DropdownMenuItem(
                    value: id,
                    child: Text(widget.nameOf(id)),
                  ),
                ),
              ],
              onChanged: (v) => setState(() => batterId = v),
            ),
          ),
        ),
        const SizedBox(height: 12),
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: PitchTheme.primaryContainer,
            borderRadius: BorderRadius.circular(20),
          ),
          child: Column(
            children: [
              Center(
                child: WagonWheel(
                  shots: isWholeTeam
                      ? wagonWheelShotsTeam(widget.inn)
                      : wagonWheelShots(widget.inn, batterId!),
                ),
              ),
              const SizedBox(height: 10),
              const WagonLegend(),
            ],
          ),
        ),
      ],
    );
  }
}

class _ScorecardNavScope extends StatefulWidget {
  final String matchId;
  final Widget child;
  const _ScorecardNavScope({required this.matchId, required this.child});

  @override
  State<_ScorecardNavScope> createState() => _ScorecardNavScopeState();
}

class _ScorecardNavScopeState extends State<_ScorecardNavScope> {
  @override
  void initState() {
    super.initState();
    NavMemory.save('scorecard', widget.matchId);
  }

  @override
  void dispose() {
    NavMemory.clear('scorecard', widget.matchId);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _ScorecardTabBody extends StatefulWidget {
  final Store store;
  final Match match;
  final String Function(String) nameOf;

  const _ScorecardTabBody({
    required this.store,
    required this.match,
    required this.nameOf,
  });

  @override
  State<_ScorecardTabBody> createState() => _ScorecardTabBodyState();
}

class _ScorecardTabBodyState extends State<_ScorecardTabBody> {
  int _selectedInnings = 0;

  @override
  void initState() {
    super.initState();
    // Default to latest active innings if 2nd innings is live
    if (widget.match.innings.length > 1 && widget.match.status == 'live') {
      _selectedInnings = widget.match.innings.length - 1;
    }
  }

  @override
  Widget build(BuildContext context) {
    final store = widget.store;
    final match = widget.match;
    final nameOf = widget.nameOf;

    // Build 2 team tabs based on innings order (or teamA / teamB if no innings yet)
    final tabTeamIds = <String>[
      if (match.innings.isNotEmpty) match.innings[0].battingTeamId else match.teamAId,
      if (match.innings.length > 1)
        match.innings[1].battingTeamId
      else
        (match.innings.isNotEmpty
            ? (match.innings[0].battingTeamId == match.teamAId
                ? match.teamBId
                : match.teamAId)
            : match.teamBId),
    ];

    final safeIdx = _selectedInnings.clamp(0, tabTeamIds.length - 1);
    final InningsState? inn =
        safeIdx < match.innings.length ? match.innings[safeIdx] : null;

    return Column(
      children: [
        // ── Clean Team Switcher Tabs (Pic Reference Style) ──
        Container(
          decoration: const BoxDecoration(
            color: PitchTheme.cardBg,
            border: Border(
              bottom: BorderSide(color: PitchTheme.hairlineBorder, width: 1),
            ),
          ),
          child: Row(
            children: [
              for (var i = 0; i < tabTeamIds.length; i++)
                Expanded(
                  child: InkWell(
                    onTap: () => setState(() => _selectedInnings = i),
                    child: Container(
                      padding: const EdgeInsets.symmetric(vertical: 13, horizontal: 8),
                      decoration: BoxDecoration(
                        border: Border(
                          bottom: BorderSide(
                            color: safeIdx == i
                                ? PitchTheme.sportsEmerald
                                : Colors.transparent,
                            width: 2.5,
                          ),
                        ),
                      ),
                      child: Text(
                        store.teamName(tabTeamIds[i]),
                        textAlign: TextAlign.center,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 13.5,
                          fontWeight:
                              safeIdx == i ? FontWeight.w800 : FontWeight.w600,
                          color: safeIdx == i
                              ? PitchTheme.slateHeading
                              : PitchTheme.slateSubdued,
                        ),
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),

        // ── Scorecard Body ──
        Expanded(
          child: inn == null
              ? const Center(
                  child: Text(
                    'Yet to bat',
                    style: TextStyle(
                      color: PitchTheme.slateSubdued,
                      fontSize: 14,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                )
              : ListView(
                  physics: const BouncingScrollPhysics(),
                  padding: const EdgeInsets.fromLTRB(12, 12, 12, 24),
                  children: [
                    _buildBattingSection(context, inn, store, match, nameOf),
                    const SizedBox(height: 12),
                    _buildBowlingSection(context, inn, store, nameOf),
                    const SizedBox(height: 12),
                    _buildPartnershipsSection(inn, nameOf),
                  ],
                ),
        ),
      ],
    );
  }

  Widget _buildBattingSection(
    BuildContext context,
    InningsState inn,
    Store store,
    Match match,
    String Function(String) nameOf,
  ) {
    final batted = inn.battingXI
        .where((pid) => inn.batting[pid]?.batted ?? false)
        .toList();
    final dnb = inn.battingXI
        .where((pid) => !(inn.batting[pid]?.batted ?? false))
        .map(nameOf)
        .toList();
    final bpo = inn.ballsPerOver > 0 ? inn.ballsPerOver : 6;
    final rr = inn.legalBalls == 0
        ? '0.00'
        : (inn.totalRuns * bpo / inn.legalBalls).toStringAsFixed(2);

    return Container(
      decoration: PitchTheme.cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _scHeaderRow('Batting', const ['R', 'B', '4s', '6s', 'S/R']),
          const Divider(height: 1, color: PitchTheme.hairlineBorder),
          if (batted.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'No batters yet',
                style: TextStyle(color: PitchTheme.slateSubdued, fontSize: 13),
              ),
            ),
          for (var i = 0; i < batted.length; i++) ...[
            _buildBatterRow(
              context,
              inn: inn,
              pid: batted[i],
              store: store,
              match: match,
              nameOf: nameOf,
            ),
            const Divider(height: 1, color: PitchTheme.hairlineBorder),
          ],
          // Extras row
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            child: Row(
              children: [
                const Text(
                  'Extras',
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: PitchTheme.slateHeading,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${inn.extrasTotal} (wd ${inn.widesRuns}, nb ${inn.noBallRuns}, b ${inn.byeRuns}, lb ${inn.legByeRuns})',
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      fontSize: 12,
                      color: PitchTheme.slateSubdued,
                      fontWeight: FontWeight.w600,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          const Divider(height: 1, color: PitchTheme.hairlineBorder),
          // Total row
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
            child: Row(
              children: [
                const Text(
                  'Total',
                  style: TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w900,
                    color: PitchTheme.slateHeading,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '${inn.totalRuns}/${inn.wickets} (${oversText(inn.legalBalls, bpo)} Ov, RR: $rr)',
                    textAlign: TextAlign.right,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w900,
                      color: PitchTheme.sportsEmerald,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
          ),
          if (dnb.isNotEmpty) ...[
            const Divider(height: 1, color: PitchTheme.hairlineBorder),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Text(
                'Yet to bat: ${dnb.join(', ')}',
                style: const TextStyle(
                  fontSize: 12,
                  color: PitchTheme.slateSubdued,
                  height: 1.35,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildBatterRow(
    BuildContext context, {
    required InningsState inn,
    required String pid,
    required Store store,
    required Match match,
    required String Function(String) nameOf,
  }) {
    final f = inn.batting[pid]!;
    final pl = store.findPlayer(pid);
    final sr = f.balls == 0 ? '0.00' : (f.runs * 100 / f.balls).toStringAsFixed(2);
    final isStriker = inn.strikerId == pid && !f.out && match.status == 'live';
    final displayName = '${nameOf(pid)}${pl?.isCaptain == true ? ' (C)' : ''}${isStriker ? ' *' : ''}';
    final dismissal = batFigStatusText(f, nameOf);

    const numStyle = TextStyle(
      fontSize: 13,
      fontWeight: FontWeight.w600,
      color: PitchTheme.slateHeading,
    );

    return InkWell(
      onTap: () => Navigator.push(
        context,
        MaterialPageRoute(
          builder: (_) => ProfileScreen(
            store: store,
            playerId: pid,
            playerName: nameOf(pid),
          ),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  flex: 5,
                  child: Text(
                    displayName,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13.5,
                      fontWeight: isStriker ? FontWeight.w900 : FontWeight.w700,
                      color: isStriker
                          ? PitchTheme.sportsEmerald
                          : PitchTheme.slateHeading,
                    ),
                  ),
                ),
                Expanded(
                  flex: 2,
                  child: Text(
                    '${f.runs}',
                    textAlign: TextAlign.right,
                    style: numStyle.copyWith(fontWeight: FontWeight.w900),
                  ),
                ),
                Expanded(flex: 2, child: Text('${f.balls}', textAlign: TextAlign.right, style: numStyle)),
                Expanded(flex: 2, child: Text('${f.fours}', textAlign: TextAlign.right, style: numStyle)),
                Expanded(flex: 2, child: Text('${f.sixes}', textAlign: TextAlign.right, style: numStyle)),
                Expanded(flex: 3, child: Text(sr, textAlign: TextAlign.right, style: numStyle)),
              ],
            ),
            const SizedBox(height: 3),
            Text(
              dismissal,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: f.out ? FontWeight.w500 : FontWeight.w700,
                color: f.out ? PitchTheme.slateSubdued : PitchTheme.sportsEmerald,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildBowlingSection(
    BuildContext context,
    InningsState inn,
    Store store,
    String Function(String) nameOf,
  ) {
    final bowlers = inn.bowling.keys.where((pid) {
      final f = inn.bowling[pid]!;
      return f.legalBalls > 0 || f.wides > 0 || f.noBalls > 0;
    }).toList();
    final bpo = inn.ballsPerOver > 0 ? inn.ballsPerOver : 6;

    return Container(
      decoration: PitchTheme.cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _scHeaderRow('Bowling', const ['O', 'M', 'R', 'W', 'ECO']),
          const Divider(height: 1, color: PitchTheme.hairlineBorder),
          if (bowlers.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'No overs bowled yet',
                style: TextStyle(color: PitchTheme.slateSubdued, fontSize: 13),
              ),
            ),
          for (var i = 0; i < bowlers.length; i++) ...[
            Builder(
              builder: (context) {
                final pid = bowlers[i];
                final f = inn.bowling[pid]!;
                final econ = f.legalBalls == 0
                    ? '0.00'
                    : (f.runs * bpo / f.legalBalls).toStringAsFixed(2);
                const numStyle = TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: PitchTheme.slateHeading,
                );
                return InkWell(
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => ProfileScreen(
                        store: store,
                        playerId: pid,
                        playerName: nameOf(pid),
                      ),
                    ),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    child: Row(
                      children: [
                        Expanded(
                          flex: 5,
                          child: Text(
                            nameOf(pid),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13.5,
                              fontWeight: FontWeight.w700,
                              color: PitchTheme.slateHeading,
                            ),
                          ),
                        ),
                        Expanded(
                          flex: 2,
                          child: Text(oversText(f.legalBalls, bpo), textAlign: TextAlign.right, style: numStyle),
                        ),
                        Expanded(flex: 2, child: Text('${f.maidens}', textAlign: TextAlign.right, style: numStyle)),
                        Expanded(flex: 2, child: Text('${f.runs}', textAlign: TextAlign.right, style: numStyle)),
                        Expanded(
                          flex: 2,
                          child: Text(
                            '${f.wickets}',
                            textAlign: TextAlign.right,
                            style: numStyle.copyWith(fontWeight: FontWeight.w900),
                          ),
                        ),
                        Expanded(flex: 3, child: Text(econ, textAlign: TextAlign.right, style: numStyle)),
                      ],
                    ),
                  ),
                );
              },
            ),
            if (i < bowlers.length - 1)
              const Divider(height: 1, color: PitchTheme.hairlineBorder),
          ],
        ],
      ),
    );
  }

  Widget _buildPartnershipsSection(
    InningsState inn,
    String Function(String) nameOf,
  ) {
    final list = partnerships(inn);
    return Container(
      decoration: PitchTheme.cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _scHeaderRow('Partnerships', const ['Runs (Balls)']),
          const Divider(height: 1, color: PitchTheme.hairlineBorder),
          if (list.isEmpty)
            const Padding(
              padding: EdgeInsets.all(16),
              child: Text(
                'No partnerships recorded yet',
                style: TextStyle(color: PitchTheme.slateSubdued, fontSize: 13),
              ),
            ),
          for (var i = 0; i < list.length; i++) ...[
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      '${i + 1}. ${nameOf(list[i].batter1Id)} & ${nameOf(list[i].batter2Id)}${list[i].unbroken ? ' *' : ''}',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: list[i].unbroken
                            ? FontWeight.w800
                            : FontWeight.w600,
                        color: list[i].unbroken
                            ? PitchTheme.sportsEmerald
                            : PitchTheme.slateHeading,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${list[i].runs} (${list[i].balls})',
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: PitchTheme.slateHeading,
                    ),
                  ),
                ],
              ),
            ),
            if (i < list.length - 1)
              const Divider(height: 1, color: PitchTheme.hairlineBorder),
          ],
        ],
      ),
    );
  }

  Widget _scHeaderRow(String title, List<String> cols) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: const BoxDecoration(
        color: PitchTheme.surfaceContainerLow,
        borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
      ),
      child: Row(
        children: [
          Expanded(
            flex: 5,
            child: Text(
              title,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: PitchTheme.slateSubdued,
              ),
            ),
          ),
          for (var i = 0; i < cols.length; i++)
            Expanded(
              flex: i == cols.length - 1 ? 3 : 2,
              child: Text(
                cols[i],
                textAlign: TextAlign.right,
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  color: PitchTheme.slateSubdued,
                ),
              ),
            ),
        ],
      ),
    );
  }
}
