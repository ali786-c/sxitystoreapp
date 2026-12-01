part of '../tournament_detail_screen.dart';

extension _OverviewTabExt on _TournamentDetailScreenState {
  Widget _buildOverviewTab(List<Match> leagueFixtures, List<Match> playoffFixtures) {
    final totalMatches = leagueFixtures.length + playoffFixtures.length;
    final completedMatches = store.matches
        .where((m) => m.tournamentId == tournament.id && m.status == 'completed')
        .length;
    final liveMatches = store.matches
        .where((m) => m.tournamentId == tournament.id && m.status == 'live')
        .length;

    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 90),
      children: [
        if (tournament.championTeamId.isNotEmpty) ...[
          Container(
            padding: const EdgeInsets.all(16),
            margin: const EdgeInsets.only(bottom: 12),
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                colors: [PitchTheme.primary, PitchTheme.primaryContainer],
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
              ),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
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
                          if (tournament.runnerUpTeamId.isNotEmpty)
                            Text(
                              'Runner-up: ${store.teamName(tournament.runnerUpTeamId)}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: Colors.white.withValues(alpha: 0.8),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
        // Tournament Progress Telemetry
        Container(
          padding: const EdgeInsets.all(16),
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: PitchTheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: PitchTheme.outlineVariant.withValues(alpha: 0.6)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.02),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.analytics_outlined, size: 18, color: PitchTheme.secondary),
                  SizedBox(width: 8),
                  Text(
                    'Tournament Progression',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14.5,
                      color: PitchTheme.onSurface,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceAround,
                children: [
                  _buildStatColumn('Total Matches', '$totalMatches', PitchTheme.onSurface),
                  _buildStatColumn('Live Now', '$liveMatches', PitchTheme.error),
                  _buildStatColumn('Completed', '$completedMatches', PitchTheme.secondary),
                  _buildStatColumn('Teams', '${tournament.teamIds.length}', PitchTheme.primary),
                ],
              ),
            ],
          ),
        ),

        // Tournament Rules & Specs Card
        Container(
          padding: const EdgeInsets.all(16),
          margin: const EdgeInsets.only(bottom: 12),
          decoration: BoxDecoration(
            color: PitchTheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: PitchTheme.outlineVariant.withValues(alpha: 0.6)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.02),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Row(
                children: [
                  Icon(Icons.rule_outlined, size: 18, color: PitchTheme.secondary),
                  SizedBox(width: 8),
                  Text(
                    'Competition Specifications',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 14.5,
                      color: PitchTheme.onSurface,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              _buildSpecRow('Competition Format', tournament.format.isNotEmpty ? tournament.format : 'Round Robin'),
              if (tournament.groups.isNotEmpty)
                _buildSpecRow('Groups', '${tournament.groups.length} Pools (${tournament.groups.keys.join(', ')})'),
              if (tournament.format != 'Knockout')
                _buildSpecRow('Playoff Structure', tournament.playoffFormat.toUpperCase()),
              _buildSpecRow('Overs Limit', '${tournament.oversLimit} Overs per side'),
              _buildSpecRow('Match Ball', tournament.ballType.isNotEmpty ? tournament.ballType : 'Tennis Ball'),
              _buildSpecRow('Primary Venue', tournament.venue.isNotEmpty ? tournament.venue : 'Official Grounds'),
              if (tournament.startDateIso.isNotEmpty)
                _buildSpecRow('Commencement', tournament.startDateIso),
              _buildSpecRow('Points for Victory', '${tournament.pointsPerWin} Points'),
              _buildSpecRow('Points for Tie / No Result', '${tournament.pointsPerTie} Point${tournament.pointsPerTie == 1 ? '' : 's'}'),
              _buildSpecRow('Net Run Rate Metric', 'ICC Standard aggregate equation'),
            ],
          ),
        ),

        // Quick Admin Actions
        Container(
          padding: const EdgeInsets.all(16),
          decoration: BoxDecoration(
            color: PitchTheme.surfaceContainerLowest,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: PitchTheme.outlineVariant.withValues(alpha: 0.6)),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.02),
                blurRadius: 6,
                offset: const Offset(0, 2),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  children: [
                    Icon(Icons.tune_outlined, size: 18, color: PitchTheme.secondary),
                    SizedBox(width: 8),
                    Text(
                      'Tournament Management',
                      style: TextStyle(
                        fontWeight: FontWeight.w800,
                        fontSize: 14.5,
                        color: PitchTheme.onSurface,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                if (isTournamentOwner) ...[
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.edit_outlined, color: PitchTheme.primary),
                    title: const Text('Edit Tournament Details', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                    subtitle: const Text('Update name, venue, ball type, overs limit', style: TextStyle(fontSize: 11, color: PitchTheme.outline)),
                    trailing: const Icon(Icons.chevron_right, size: 18),
                    onTap: _editTournamentDetails,
                  ),
                  const Divider(height: 1),
                ],
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.groups_outlined, color: PitchTheme.primary),
                  title: const Text('Player Auction / Draft', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                  subtitle: const Text('Live bidding & team draft management', style: TextStyle(fontSize: 11, color: PitchTheme.outline)),
                  trailing: const Icon(Icons.chevron_right, size: 18),
                  onTap: () => Navigator.push(
                    context,
                    MaterialPageRoute(
                      builder: (_) => DraftListScreen(
                        store: store,
                        initialTournamentId: tournament.id,
                      ),
                    ),
                  ),
                ),
                const Divider(height: 1),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.share_outlined, color: PitchTheme.primary),
                  title: const Text('Share Points Table', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                  subtitle: const Text('Export branded PNG standings card', style: TextStyle(fontSize: 11, color: PitchTheme.outline)),
                  trailing: const Icon(Icons.chevron_right, size: 18),
                  onTap: () => sharePointsTableImage(context, store, tournament),
                ),
              const Divider(height: 1),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.calculate_outlined, color: PitchTheme.primary),
                title: const Text('Qualification Scenarios', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                subtitle: const Text('Mathematical qualification chances & pathways', style: TextStyle(fontSize: 11, color: PitchTheme.outline)),
                trailing: const Icon(Icons.chevron_right, size: 18),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => QualificationChancesScreen(
                      store: store,
                      initialTournamentId: tournament.id,
                    ),
                  ),
                ),
              ),
              const Divider(height: 1),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.functions_outlined, color: PitchTheme.primary),
                title: const Text('ICC NRR Calculator', style: TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                subtitle: const Text('Run rate differential simulator for remaining matches', style: TextStyle(fontSize: 11, color: PitchTheme.outline)),
                trailing: const Icon(Icons.chevron_right, size: 18),
                onTap: () => Navigator.push(
                  context,
                  MaterialPageRoute(
                    builder: (_) => NrrCalculatorScreen(
                      store: store,
                      initialTournamentId: tournament.id,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
      ],
    );
  }

  Widget _buildStatColumn(String label, String value, Color color) {
    return Column(
      children: [
        Text(
          value,
          style: TextStyle(
            fontWeight: FontWeight.w900,
            fontSize: 20,
            color: color,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          label,
          style: const TextStyle(
            fontSize: 11,
            color: PitchTheme.outline,
            fontWeight: FontWeight.w600,
          ),
        ),
      ],
    );
  }

  Widget _buildSpecRow(String title, String val) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(title, style: const TextStyle(color: PitchTheme.outline, fontSize: 12.5)),
          const SizedBox(width: 8),
          Flexible(
            child: Text(
              val,
              style: const TextStyle(
                fontWeight: FontWeight.w700,
                fontSize: 13,
                color: PitchTheme.onSurface,
              ),
              textAlign: TextAlign.end,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}
