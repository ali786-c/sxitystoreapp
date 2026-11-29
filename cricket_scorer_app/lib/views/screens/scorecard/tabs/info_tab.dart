part of '../scorecard_screen.dart';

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

