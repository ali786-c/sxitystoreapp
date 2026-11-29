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


part 'tabs/summary_tab.dart';
part 'tabs/scorecard_tab.dart';
part 'tabs/super_stars_tab.dart';
part 'tabs/balls_tab.dart';
part 'tabs/info_tab.dart';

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

