part of '../tournament_detail_screen.dart';

/// Visual Knockout / Playoff Bracket tab showing Round of 16 -> Quarterfinals
/// -> Semifinals / IPL Page Playoffs -> Grand Final progression.
class _BracketTab extends StatelessWidget {
  final Store store;
  final Tournament tournament;
  final List<Match> playoffFixtures;

  const _BracketTab({
    required this.store,
    required this.tournament,
    required this.playoffFixtures,
  });

  String _stageHeading(String stage) {
    if (stage.startsWith('roundOf16')) return 'Round of 16';
    if (stage.startsWith('quarterfinal')) return 'Quarterfinals';
    if (stage == 'qualifier1' || stage == 'eliminator' || stage == 'qualifier2') {
      return 'Page Playoffs';
    }
    if (stage.startsWith('semifinal')) return 'Semifinals';
    if (stage == 'final') return 'Grand Final';
    return 'Playoffs';
  }

  @override
  Widget build(BuildContext context) {
    if (playoffFixtures.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Container(
            padding: const EdgeInsets.all(24),
            decoration: PitchTheme.cardDecoration(),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(
                  Icons.account_tree_outlined,
                  size: 44,
                  color: PitchTheme.outline,
                ),
                const SizedBox(height: 10),
                const Text(
                  'No Bracket Fixtures Yet',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: PitchTheme.onSurface,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  tournament.format == 'Knockout'
                      ? 'Generate Knockout fixtures from the Fixtures tab to view the bracket.'
                      : 'Knockout bracket will appear automatically once the league stage finishes or playoffs are scheduled.',
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontSize: 12.5,
                    color: PitchTheme.outline,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    // Group fixtures by round heading in chronological stage order
    final grouped = <String, List<Match>>{};
    for (final m in playoffFixtures) {
      final heading = _stageHeading(m.stage);
      grouped.putIfAbsent(heading, () => []).add(m);
    }

    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 90),
      children: [
        if (tournament.championTeamId.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.all(16),
            margin: const EdgeInsets.only(bottom: 16),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [PitchTheme.primary, PitchTheme.primaryContainer],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: PitchTheme.tertiaryFixed.withValues(alpha: 0.2),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.emoji_events,
                    color: PitchTheme.tertiaryFixed,
                    size: 28,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'TOURNAMENT CHAMPION',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w800,
                          letterSpacing: 1.0,
                          color: PitchTheme.tertiaryFixed,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        store.teamName(tournament.championTeamId),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.w900,
                          color: Colors.white,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ],
        for (final entry in grouped.entries) ...[
          Padding(
            padding: const EdgeInsets.only(bottom: 8, top: 4),
            child: Text(
              entry.key.toUpperCase(),
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w800,
                letterSpacing: 0.8,
                color: PitchTheme.primary,
              ),
            ),
          ),
          for (final m in entry.value) _bracketMatchCard(context, m),
          const SizedBox(height: 10),
        ],
      ],
    );
  }

  Widget _bracketMatchCard(BuildContext context, Match m) {
    final nameA = m.teamAId.isEmpty ? 'TBD' : store.teamName(m.teamAId);
    final nameB = m.teamBId.isEmpty ? 'TBD' : store.teamName(m.teamBId);
    final winnerId = matchWinnerId(m);
    final isLive = m.status == 'live';
    final isDone = m.status == 'completed';

    Widget teamRow(String teamId, String name) {
      final isWinner = winnerId != null && winnerId == teamId;
      String score = '';
      for (final inn in m.innings) {
        if (inn.battingTeamId == teamId) {
          score =
              '${inn.totalRuns}/${inn.wickets} (${oversText(inn.legalBalls, inn.ballsPerOver)})';
          break;
        }
      }
      return Row(
        children: [
          if (isWinner)
            const Padding(
              padding: EdgeInsets.only(right: 6),
              child: Icon(
                Icons.check_circle,
                size: 15,
                color: PitchTheme.secondary,
              ),
            ),
          Expanded(
            child: Text(
              name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontWeight: isWinner ? FontWeight.w900 : FontWeight.w700,
                fontSize: 13.5,
                color: teamId.isEmpty ? PitchTheme.outline : PitchTheme.onSurface,
              ),
            ),
          ),
          if (score.isNotEmpty) ...[
            const SizedBox(width: 8),
            Text(
              score,
              style: TextStyle(
                fontWeight: isWinner ? FontWeight.w900 : FontWeight.w700,
                fontSize: 12.5,
                color: isWinner ? PitchTheme.secondary : PitchTheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      );
    }

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(14),
      decoration: PitchTheme.cardDecoration(),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  m.matchTitle.isNotEmpty ? m.matchTitle : m.stage.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w800,
                    color: PitchTheme.outline,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: isLive
                      ? PitchTheme.error
                      : (isDone
                            ? PitchTheme.secondaryContainer
                            : PitchTheme.surfaceContainerLow),
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  isLive ? 'LIVE' : (isDone ? 'DONE' : m.status.toUpperCase()),
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w800,
                    color: isLive
                        ? Colors.white
                        : (isDone
                              ? PitchTheme.onSecondaryContainer
                              : PitchTheme.onSurfaceVariant),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          teamRow(m.teamAId, nameA),
          const Divider(height: 14, color: PitchTheme.surfaceContainerLow),
          teamRow(m.teamBId, nameB),
          if (m.resultText.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text(
              m.resultText,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w700,
                color: PitchTheme.secondary,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
