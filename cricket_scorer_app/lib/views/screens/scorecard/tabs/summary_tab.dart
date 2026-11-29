part of '../scorecard_screen.dart';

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

  Widget _superOverSummaryCard() {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: PitchTheme.cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Icon(
                Icons.flash_on,
                size: 16,
                color: PitchTheme.secondary,
              ),
              const SizedBox(width: 6),
              const Expanded(
                child: Text(
                  'Super Over Summary',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 14,
                    color: PitchTheme.onSurface,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          for (var i = 0; i < match.superOverInnings.length; i++) ...[
            if (i > 0)
              const Divider(height: 14, color: PitchTheme.surfaceContainerLow),
            Row(
              children: [
                Expanded(
                  child: Text(
                    'R${i ~/ 2 + 1} • ${store.teamName(match.superOverInnings[i].battingTeamId)}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontWeight: FontWeight.w700,
                      fontSize: 13,
                      color: PitchTheme.onSurface,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Text(
                  '${match.superOverInnings[i].totalRuns}/${match.superOverInnings[i].wickets} '
                  '(${oversText(match.superOverInnings[i].legalBalls, match.superOverInnings[i].ballsPerOver)} ov)',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 13,
                    color: PitchTheme.primary,
                  ),
                ),
              ],
            ),
            if (match.superOverInnings[i].events.isNotEmpty) ...[
              const SizedBox(height: 6),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                child: Row(
                  children: [
                    for (final e in match.superOverInnings[i].events)
                      Container(
                        margin: const EdgeInsets.only(right: 4),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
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
                            fontSize: 11,
                            fontWeight: FontWeight.w800,
                            color: (e.isWicket ||
                                    (e.batRuns >= 4 && e.extraType == 'none'))
                                ? Colors.white
                                : PitchTheme.onSurface,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ],
        ],
      ),
    );
  }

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
        if (match.superOverInnings.isNotEmpty) ...[
          _superOverSummaryCard(),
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
            if ((strikerId.isNotEmpty && !(sf?.out ?? false)) ||
                (nonStrikerId.isNotEmpty && !(nsf?.out ?? false))) ...[
              _summaryTableHeader(
                label: 'Batter',
                cols: const ['R', 'B', '4s', '6s', 'SR'],
              ),
              if (strikerId.isNotEmpty && !(sf?.out ?? false))
                _summaryBatterRow(
                  name: '${nameOf(strikerId)} *',
                  fig: sf,
                  isActive: true,
                ),
              if (nonStrikerId.isNotEmpty && !(nsf?.out ?? false))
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
          if (activeInn != null && activeInn.events.isNotEmpty) ...[
            const Divider(height: 22, color: PitchTheme.hairlineBorder),
            _buildThisOverStrip(activeInn, bpo),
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

  Widget _buildThisOverStrip(InningsState inn, int bpo) {
    final currentOverIdx = inn.legalBalls ~/ bpo;
    final currentOverEvents = <BallEvent>[];
    final lastOverEvents = <BallEvent>[];
    final prevOverIdx = currentOverIdx > 0 ? currentOverIdx - 1 : -1;

    var legalSeen = 0;
    for (final e in inn.events) {
      final overOfBall = legalSeen ~/ bpo;
      if (overOfBall == currentOverIdx) {
        currentOverEvents.add(e);
      } else if (overOfBall == prevOverIdx) {
        lastOverEvents.add(e);
      }
      if (e.legalBall) legalSeen++;
    }

    final showingCurrent = currentOverEvents.isNotEmpty;
    final events = showingCurrent ? currentOverEvents : lastOverEvents;
    if (events.isEmpty) return const SizedBox.shrink();

    final overNum = (showingCurrent ? currentOverIdx : prevOverIdx) + 1;
    final overRuns = events.fold<int>(0, (sum, e) => sum + e.totalRuns);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            Text(
              showingCurrent ? 'This Over (Ov $overNum)' : 'Last Over (Ov $overNum)',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w800,
                color: PitchTheme.slateHeading,
              ),
            ),
            Text(
              '$overRuns runs',
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w700,
                color: PitchTheme.sportsEmerald,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          physics: const BouncingScrollPhysics(),
          child: Row(
            children: [
              for (var i = 0; i < events.length; i++) ...[
                if (i > 0) const SizedBox(width: 6),
                _overBallPill(events[i]),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _overBallPill(BallEvent e) {
    String label;
    Color bg;
    Color fg;
    Color border;

    if (e.isWicket) {
      label = e.totalRuns > 0 ? 'W+${e.totalRuns}' : 'W';
      bg = PitchTheme.liveRed;
      fg = Colors.white;
      border = PitchTheme.liveRed;
    } else if (e.extraType == 'wide') {
      label = e.extraRuns > 0 ? 'Wd+${e.extraRuns}' : 'Wd';
      bg = const Color(0xFFFEF3C7);
      fg = const Color(0xFF92400E);
      border = const Color(0xFFF59E0B).withValues(alpha: 0.4);
    } else if (e.extraType == 'noBall') {
      label = e.batRuns > 0 ? 'NB+${e.batRuns}' : 'NB';
      bg = const Color(0xFFFEF3C7);
      fg = const Color(0xFF92400E);
      border = const Color(0xFFF59E0B).withValues(alpha: 0.4);
    } else if (e.extraType == 'bye') {
      label = '${e.totalRuns}B';
      bg = PitchTheme.surfaceContainerLow;
      fg = PitchTheme.slateHeading;
      border = PitchTheme.hairlineBorder;
    } else if (e.extraType == 'legBye') {
      label = '${e.totalRuns}LB';
      bg = PitchTheme.surfaceContainerLow;
      fg = PitchTheme.slateHeading;
      border = PitchTheme.hairlineBorder;
    } else if (e.batRuns == 6) {
      label = '6';
      bg = PitchTheme.primary;
      fg = PitchTheme.tertiaryFixed;
      border = PitchTheme.primary;
    } else if (e.batRuns == 4) {
      label = '4';
      bg = PitchTheme.sportsEmerald;
      fg = Colors.white;
      border = PitchTheme.sportsEmerald;
    } else if (e.totalRuns == 0) {
      label = '•';
      bg = PitchTheme.surfaceContainerLow;
      fg = PitchTheme.slateSubdued;
      border = PitchTheme.hairlineBorder;
    } else {
      label = '${e.totalRuns}';
      bg = PitchTheme.cardBg;
      fg = PitchTheme.slateHeading;
      border = PitchTheme.hairlineBorder;
    }

    return Container(
      constraints: const BoxConstraints(minWidth: 32, minHeight: 32),
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: border, width: 0.9),
      ),
      child: Text(
        label,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w900,
          color: fg,
        ),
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

