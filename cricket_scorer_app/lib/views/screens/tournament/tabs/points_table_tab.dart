part of '../tournament_detail_screen.dart';

extension _PointsTableTabExt on _TournamentDetailScreenState {
  Widget _buildPointsTableTab(List<PointsRow> rows, Set<String> qualifierIds) {
    final grouped = groupPointsTables(tournament, store.matches);
    final hasGroups = tournament.groups.isNotEmpty;
    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 90),
      children: [
        if (rows.isEmpty)
          Container(
            padding: const EdgeInsets.all(28),
            decoration: BoxDecoration(
              color: PitchTheme.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: PitchTheme.outlineVariant.withValues(alpha: 0.6)),
            ),
            child: const Column(
              children: [
                Icon(Icons.table_chart_outlined, size: 40, color: PitchTheme.outline),
                SizedBox(height: 10),
                Text(
                  'Points Table Empty',
                  style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: PitchTheme.onSurface,
                  ),
                ),
                SizedBox(height: 4),
                Text(
                  'Enroll teams and record matches to see standings.',
                  textAlign: TextAlign.center,
                  style: TextStyle(fontSize: 12, color: PitchTheme.outline),
                ),
              ],
            ),
          )
        else if (hasGroups) ...[
          for (final entry in grouped.entries) ...[
            Padding(
              padding: const EdgeInsets.only(bottom: 8, top: 4),
              child: Text(
                entry.key.toUpperCase(),
                style: const TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 0.8,
                  color: PitchTheme.primary,
                ),
              ),
            ),
            _buildSinglePointsTable(entry.value, qualifierIds),
            const SizedBox(height: 16),
          ],
        ] else
          _buildSinglePointsTable(rows, qualifierIds),
      ],
    );
  }

  Widget _buildSinglePointsTable(List<PointsRow> rows, Set<String> qualifierIds) {
    return Container(
            decoration: BoxDecoration(
              color: PitchTheme.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: PitchTheme.outlineVariant.withValues(alpha: 0.6)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.03),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                physics: const BouncingScrollPhysics(),
                child: DataTable(
                  headingRowColor: WidgetStateProperty.all(PitchTheme.surfaceContainerLow),
                  columnSpacing: 16,
                  headingTextStyle: const TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 12,
                    color: PitchTheme.onSurface,
                    letterSpacing: 0.4,
                  ),
                  dataTextStyle: const TextStyle(
                    fontSize: 13,
                    color: PitchTheme.onSurface,
                    fontWeight: FontWeight.w600,
                  ),
                  columns: const [
                    DataColumn(label: Text('TEAM')),
                    DataColumn(label: Text('P')),
                    DataColumn(label: Text('W')),
                    DataColumn(label: Text('L')),
                    DataColumn(label: Text('T')),
                    DataColumn(label: Text('PTS')),
                    DataColumn(label: Text('RUN RATE')),
                  ],
                  rows: [
                    for (var i = 0; i < rows.length; i++)
                      DataRow(
                        color: qualifierIds.contains(rows[i].teamId)
                            ? WidgetStateProperty.all(
                                PitchTheme.secondaryContainer.withValues(alpha: 0.2),
                              )
                            : null,
                        cells: [
                          DataCell(
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                CaptainAvatar(store: store, teamId: rows[i].teamId),
                                const SizedBox(width: 8),
                                ConstrainedBox(
                                  constraints: const BoxConstraints(maxWidth: 140),
                                  child: Text(
                                    store.teamName(rows[i].teamId),
                                    style: const TextStyle(fontWeight: FontWeight.w700),
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (qualifierIds.contains(rows[i].teamId)) ...[
                                  const SizedBox(width: 6),
                                  _qualificationFinal
                                      ? const QBadge()
                                      : const QBadge(provisional: true),
                                ],
                                if (tournament.pointsTableOverrides.containsKey(rows[i].teamId)) ...[
                                  const SizedBox(width: 6),
                                  const Icon(Icons.edit, size: 14, color: Colors.amber),
                                ],
                              ],
                            ),
                            onTap: isTournamentOwner ? () => _editPointsRow(rows[i]) : null,
                          ),
                          DataCell(Text('${rows[i].played}'), onTap: isTournamentOwner ? () => _editPointsRow(rows[i]) : null),
                          DataCell(Text('${rows[i].won}'), onTap: isTournamentOwner ? () => _editPointsRow(rows[i]) : null),
                          DataCell(Text('${rows[i].lost}'), onTap: isTournamentOwner ? () => _editPointsRow(rows[i]) : null),
                          DataCell(Text('${rows[i].tied}'), onTap: isTournamentOwner ? () => _editPointsRow(rows[i]) : null),
                          DataCell(
                            Text(
                              '${rows[i].points}',
                              style: const TextStyle(
                                fontWeight: FontWeight.w900,
                                color: PitchTheme.secondary,
                                fontSize: 14,
                              ),
                            ),
                            onTap: isTournamentOwner ? () => _editPointsRow(rows[i]) : null,
                          ),
                          DataCell(
                            Text(
                              rows[i].nrr >= 0
                                  ? '+${rows[i].nrr.toStringAsFixed(3)}'
                                  : rows[i].nrr.toStringAsFixed(3),
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: rows[i].nrr >= 0
                                    ? PitchTheme.secondary
                                    : PitchTheme.error,
                              ),
                            ),
                            onTap: isTournamentOwner ? () => _editPointsRow(rows[i]) : null,
                          ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          );
  }
}
