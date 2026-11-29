part of '../scorecard_screen.dart';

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
    final batted = <String>[
      ...inn.battingXI.where((pid) => inn.batting[pid]?.batted ?? false),
      ...inn.batting.keys.where((pid) =>
          (inn.batting[pid]?.batted ?? false) && !inn.battingXI.contains(pid)),
    ];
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
