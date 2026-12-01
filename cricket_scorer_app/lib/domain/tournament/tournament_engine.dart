// 60Score tournament engine — automatic points table, NRR-based ranking,
// multi-group standings, knockout brackets with auto-byes, playoff qualification,
// semifinal/page seeding, grand-final assignment, and champion lifecycle.
//
// Built on top of computePointsTable() in scoring.dart (ICC aggregate NRR,
// legal-ball overs, all-out = full quota, chase = actual balls faced).
import 'package:cricket_scorer_app/domain/scoring/scoring.dart';
import 'package:cricket_scorer_app/models/models.dart';

int _fixtureSeq = 0;

/// Minimal store surface the playoff engine needs. [Store] satisfies this
/// interface implicitly (Dart structural interfaces), so call sites keep
/// passing the real Store while tests use a fake.
abstract class PlayoffStore {
  Tournament? tournamentById(String? id);
  String teamName(String id);
  List<Match> get matches;
  Future<void> persist();
  Future<void> upsertMatch(Match m);
}

/// Outcome of a playoff recalculation pass.
class PlayoffUpdate {
  final bool changed;
  final bool needsConfirmation;
  final String message;
  final List<String> finalQualifiers;
  final List<String> provisionalQualifiers;

  const PlayoffUpdate({
    this.changed = false,
    this.needsConfirmation = false,
    this.message = '',
    this.finalQualifiers = const [],
    this.provisionalQualifiers = const [],
  });
}

int _stageSortRank(String stage) {
  if (stage.startsWith('roundOf16')) return 10;
  if (stage.startsWith('quarterfinal')) return 20;
  switch (stage) {
    case 'qualifier1':
      return 30;
    case 'eliminator':
      return 31;
    case 'semifinal1':
      return 32;
    case 'semifinal2':
      return 33;
    case 'qualifier2':
      return 34;
    case 'playoff':
      return 35;
    case 'final':
      return 40;
    default:
      return 99;
  }
}

/// League-stage fixtures of a tournament (excludes knockout/playoff stages).
List<Match> leagueMatchesOf(String tournamentId, List<Match> all) => all
    .where(
      (m) =>
          m.tournamentId == tournamentId &&
          (m.stage == 'league' || m.stage.isEmpty),
    )
    .toList();

/// Playoff / Knockout fixtures of a tournament, ordered Round of 16 -> QF -> SF/Page -> Final.
List<Match> playoffMatchesOf(String tournamentId, List<Match> all) {
  final list = all
      .where(
        (m) =>
            m.tournamentId == tournamentId &&
            m.stage != 'league' &&
            m.stage.isNotEmpty,
      )
      .toList();
  list.sort((a, b) {
    final c = _stageSortRank(a.stage).compareTo(_stageSortRank(b.stage));
    if (c != 0) return c;
    return a.stage.compareTo(b.stage);
  });
  return list;
}

/// A fixture is finalized when it can no longer change the table:
/// completed, no-result, or cancelled.
bool _fixtureFinalized(Match m) =>
    m.status == 'completed' ||
    m.status == 'noResult' ||
    m.status == 'cancelled';

/// True when every league fixture is finalized.
bool leagueStageFinalized(String tournamentId, List<Match> all) {
  final league = leagueMatchesOf(tournamentId, all);
  if (league.isEmpty) return false;
  return league.every(_fixtureFinalized);
}

/// Effective number of qualifying spots for [t].
int effectiveQualifiersCount(Tournament t) {
  if (t.qualifiersCount > 0) return t.qualifiersCount;
  if (t.format == 'Knockout') return 0;
  switch (t.playoffFormat) {
    case 'direct_final':
      return 2;
    case 'none':
      return 1;
    case 'semis':
    case 'page':
    default:
      return 4;
  }
}

/// Winner's team ID for a completed match, or null for ties / no-results /
/// unfinished matches. Never guesses from a live score.
String? matchWinnerId(Match m) {
  if (m.status != 'completed') return null;
  if (m.innings.length < 2) return null;
  final i1 = m.innings[0];
  final i2 = m.innings[1];

  // Super over winner check first
  final soWinner = superOverWinnerId(m);
  if (soWinner != null) return soWinner;

  if (i2.target > 0) {
    if (i2.totalRuns >= i2.target) return i2.battingTeamId;
    if (i2.totalRuns < i2.target - 1) return i1.battingTeamId;
    return null; // Tie
  }

  if (i1.totalRuns == i2.totalRuns) return null;
  return i1.totalRuns > i2.totalRuns ? i1.battingTeamId : i2.battingTeamId;
}

/// Teams mathematically guaranteed a top-[spots] finish on points alone.
List<String> guaranteedQualifiers(
  List<PointsRow> table,
  List<Match> leagueMatches, {
  int spots = 4,
  int pointsPerWin = 2,
}) {
  if (spots <= 0 || table.isEmpty) return const [];
  final remaining = <String, int>{};
  for (final m in leagueMatches) {
    if (_fixtureFinalized(m)) continue;
    remaining[m.teamAId] = (remaining[m.teamAId] ?? 0) + 1;
    remaining[m.teamBId] = (remaining[m.teamBId] ?? 0) + 1;
  }
  final guaranteed = <String>[];
  for (final row in table) {
    var canExceed = 0;
    for (final other in table) {
      if (other.teamId == row.teamId) continue;
      final maxOther =
          other.points + pointsPerWin * (remaining[other.teamId] ?? 0);
      if (maxOther > row.points) canExceed++;
    }
    if (canExceed < spots) guaranteed.add(row.teamId);
  }
  return guaranteed;
}

/// Points table for the LEAGUE stage only (playoff matches never pollute it).
List<PointsRow> leaguePointsTable(Tournament t, List<Match> allMatches) {
  var tids = t.teamIds;
  if (tids.isEmpty) {
    final derived = <String>{};
    for (final m in allMatches) {
      if (m.tournamentId == t.id) {
        if (m.teamAId.isNotEmpty) derived.add(m.teamAId);
        if (m.teamBId.isNotEmpty) derived.add(m.teamBId);
      }
    }
    tids = derived.toList();
  }
  return computePointsTable(
    t.id,
    tids,
    allMatches.where((m) => m.stage == 'league' || m.stage.isEmpty).toList(),
    pointsAdjustments: t.pointsAdjustments,
    pointsTableOverrides: t.pointsTableOverrides,
    pointsPerWin: t.pointsPerWin,
    pointsPerTie: t.pointsPerTie,
    pointsPerNoResult: t.pointsPerNoResult,
  );
}

/// Per-group points tables when [t.groups] is configured; otherwise returns
/// `{'All Teams': leaguePointsTable(t, allMatches)}`.
Map<String, List<PointsRow>> groupPointsTables(
  Tournament t,
  List<Match> allMatches,
) {
  if (t.groups.isEmpty) {
    return {'Standings': leaguePointsTable(t, allMatches)};
  }
  final leagueOnly = allMatches
      .where((m) => m.stage == 'league' || m.stage.isEmpty)
      .toList();
  final out = <String, List<PointsRow>>{};
  for (final entry in t.groups.entries) {
    final groupMatches = leagueOnly
        .where(
          (m) =>
              m.tournamentId == t.id &&
              (m.groupId == entry.key ||
                  (m.groupId.isEmpty &&
                      entry.value.contains(m.teamAId) &&
                      entry.value.contains(m.teamBId))),
        )
        .toList();
    out[entry.key] = computePointsTable(
      t.id,
      entry.value,
      groupMatches,
      pointsAdjustments: t.pointsAdjustments,
      pointsTableOverrides: t.pointsTableOverrides,
      pointsPerWin: t.pointsPerWin,
      pointsPerTie: t.pointsPerTie,
      pointsPerNoResult: t.pointsPerNoResult,
    );
  }
  return out;
}

/// Picks the advancing team from a playoff/knockout match:
/// 1. Normal winner via [matchWinnerId].
/// 2. If `m.status == 'noResult'` (washed out), advances the higher-ranked
///    league seed from [seedOrder] (earlier index = higher seed).
String? _playoffAdvancingTeam(Match m, List<String> seedOrder) {
  final winner = matchWinnerId(m);
  if (winner != null) return winner;
  if (m.status == 'noResult') {
    if (m.teamAId.isNotEmpty && m.teamBId.isEmpty) return m.teamAId;
    if (m.teamBId.isNotEmpty && m.teamAId.isEmpty) return m.teamBId;
    if (m.teamAId.isNotEmpty && m.teamBId.isNotEmpty) {
      final idxA = seedOrder.indexOf(m.teamAId);
      final idxB = seedOrder.indexOf(m.teamBId);
      if (idxA != -1 && idxB != -1) {
        return idxA <= idxB ? m.teamAId : m.teamBId;
      }
      if (idxA != -1) return m.teamAId;
      if (idxB != -1) return m.teamBId;
      return m.teamAId;
    }
  }
  return null;
}

/// Recompute qualification, knockout bracket progression, playoff assignments,
/// and tournament champion lifecycle for [tournamentId].
Future<PlayoffUpdate> applyPlayoffUpdate(
  PlayoffStore store,
  String tournamentId, {
  bool force = false,
}) async {
  final t = store.tournamentById(tournamentId);
  if (t == null) return const PlayoffUpdate(message: 'Tournament not found');
  final all = store.matches;
  final tournamentMatches =
      all.where((m) => m.tournamentId == tournamentId).toList();
  var changed = false;
  final notes = <String>[];

  // ---------- 1. Linked Knockout Bracket Progression (nextMatchId/nextSlot) ----------
  final byId = <String, Match>{for (final m in tournamentMatches) m.id: m};
  bool playoffStarted(Match? m) =>
      m != null && (m.status == 'live' || m.status == 'completed');

  for (final m in tournamentMatches) {
    if (m.nextMatchId.isEmpty || m.nextSlot.isEmpty) continue;
    final target = byId[m.nextMatchId];
    if (target == null || playoffStarted(target)) continue;
    final adv = _playoffAdvancingTeam(m, t.qualifiedTeamIds);
    if (adv == null || adv.isEmpty) continue;
    if (m.nextSlot == 'A' && target.teamAId != adv) {
      target.teamAId = adv;
      changed = true;
      notes.add('${target.matchTitle} Team A: ${store.teamName(adv)}');
    } else if (m.nextSlot == 'B' && target.teamBId != adv) {
      target.teamBId = adv;
      changed = true;
      notes.add('${target.matchTitle} Team B: ${store.teamName(adv)}');
    }
  }

  // ---------- 2. League Table & Qualification ----------
  final table = leaguePointsTable(t, all);
  if (table.isEmpty && t.format != 'Knockout') {
    if (changed) await store.persist();
    return PlayoffUpdate(
      changed: changed,
      message: notes.isEmpty ? 'No teams' : notes.join(' · '),
    );
  }

  final league = leagueMatchesOf(tournamentId, all);
  final finalized = (league.isNotEmpty && league.every(_fixtureFinalized)) ||
      (t.qualificationFinalized && t.qualifiedTeamIds.isNotEmpty);

  Match? playoffByStage(String stage) {
    for (final m in store.matches) {
      if (m.tournamentId == tournamentId && m.stage == stage) return m;
    }
    return null;
  }

  var sf1 = playoffByStage('semifinal1');
  var sf2 = playoffByStage('semifinal2');
  var q1 = playoffByStage('qualifier1');
  var elim = playoffByStage('eliminator');
  var q2 = playoffByStage('qualifier2');
  var fin = playoffByStage('final');
  final anyPlayoffStarted = playoffStarted(sf1) ||
      playoffStarted(sf2) ||
      playoffStarted(q1) ||
      playoffStarted(elim) ||
      playoffStarted(q2) ||
      playoffStarted(fin);

  final spots = effectiveQualifiersCount(t);
  List<String> finalQ = [];
  if (t.format != 'Knockout' && finalized) {
    if (league.isNotEmpty) {
      if (t.groups.length >= 2 && spots >= t.groups.length) {
        // Multi-group qualification: guarantee top (spots ~/ groups) per group first,
        // then fill remaining wildcard spots by highest points / NRR across groups.
        final gTables = groupPointsTables(t, all);
        final basePerGroup = spots ~/ gTables.length;
        final picked = <String>[];
        final leftovers = <PointsRow>[];
        for (final gRows in gTables.values) {
          picked.addAll(gRows.take(basePerGroup).map((r) => r.teamId));
          if (gRows.length > basePerGroup) {
            leftovers.addAll(gRows.skip(basePerGroup));
          }
        }
        if (picked.length < spots && leftovers.isNotEmpty) {
          leftovers.sort((a, b) {
            final p = b.points.compareTo(a.points);
            if (p != 0) return p;
            final n = b.nrr.compareTo(a.nrr);
            if (n != 0) return n;
            return b.won.compareTo(a.won);
          });
          picked.addAll(
            leftovers.take(spots - picked.length).map((r) => r.teamId),
          );
        }
        finalQ = picked.take(spots).toList();
      } else {
        finalQ = table.take(spots).map((r) => r.teamId).toList();
      }
    } else {
      finalQ = t.qualifiedTeamIds;
    }

    final previouslyFinalized = t.qualificationFinalized;
    final storedQ = t.qualifiedTeamIds;
    final qChanged =
        storedQ.length != finalQ.length ||
        !Iterable.generate(finalQ.length).every((i) => storedQ[i] == finalQ[i]);

    if (!previouslyFinalized || (qChanged && !anyPlayoffStarted)) {
      final needsConfirm = previouslyFinalized && qChanged && !force;
      if (needsConfirm) {
        if (changed) await store.persist();
        return PlayoffUpdate(
          needsConfirmation: true,
          message:
              'League results changed after qualification was locked. '
              'Confirm to reseed the playoffs with the corrected standings.',
          finalQualifiers: finalQ,
        );
      }
      t.qualifiedTeamIds = finalQ;
      t.qualificationFinalized = true;
      changed = true;
      notes.add('Qualified: ${finalQ.map(store.teamName).join(', ')}');
    } else if (qChanged && anyPlayoffStarted) {
      if (changed) await store.persist();
      return PlayoffUpdate(
        needsConfirmation: true,
        message:
            'League standings changed but the playoffs have already started. '
            'Reseeding is blocked to protect completed playoff matches.',
        finalQualifiers: storedQ,
      );
    }

    // ---------- 3. Auto-create Playoff Fixtures if none exist ----------
    final existingPlayoffs = playoffMatchesOf(tournamentId, store.matches);
    if (existingPlayoffs.isEmpty &&
        t.playoffFormat != 'none' &&
        finalQ.isNotEmpty) {
      var baseDate = DateTime.now();
      for (final m in league) {
        final p = DateTime.tryParse(m.dateIso);
        if (p != null && p.isAfter(baseDate)) baseDate = p;
      }
      final ts = DateTime.now().millisecondsSinceEpoch;
      final overs = t.oversLimit;
      final ballType = t.ballType.isNotEmpty ? t.ballType : 'Tennis Ball';
      final venue = t.venue;

      Match makePlayoffMatch(
        String stage,
        String title,
        int dayOffset,
        String teamA,
        String teamB,
      ) {
        return Match(
          id: 'playoff_${t.id}_${stage}_${ts}_$dayOffset',
          tournamentId: t.id,
          teamAId: teamA,
          teamBId: teamB,
          xiA: const [],
          xiB: const [],
          oversLimit: overs,
          ballsPerOver: 6,
          venue: venue,
          dateIso: baseDate.add(Duration(days: dayOffset)).toIso8601String(),
          stage: stage,
          matchTitle: title,
          ballType: ballType,
          status: 'upcoming',
          tossWinnerId: '',
          tossDecision: 'bat',
          creatorId: t.creatorId,
        );
      }

      if (t.playoffFormat == 'semis' && finalQ.length >= 4) {
        // For 2 groups: finalQ is [A1, A2, B1, B2] -> SF1 A1 vs B2, SF2 B1 vs A2
        final sf1A = finalQ[0];
        final sf1B = t.groups.length == 2 ? finalQ[3] : finalQ[3];
        final sf2A = t.groups.length == 2 ? finalQ[2] : finalQ[1];
        final sf2B = t.groups.length == 2 ? finalQ[1] : finalQ[2];
        final sf1Title = t.groups.length == 2
            ? 'Semi Final 1 (A1 vs B2)'
            : 'Semi Final 1 (1st vs 4th)';
        final sf2Title = t.groups.length == 2
            ? 'Semi Final 2 (B1 vs A2)'
            : 'Semi Final 2 (2nd vs 3rd)';

        await store.upsertMatch(makePlayoffMatch('semifinal1', sf1Title, 1, sf1A, sf1B));
        await store.upsertMatch(makePlayoffMatch('semifinal2', sf2Title, 1, sf2A, sf2B));
        await store.upsertMatch(makePlayoffMatch('final', 'Grand Final', 2, '', ''));
        changed = true;
        notes.add('Auto-scheduled Semifinals & Grand Final');
      } else if (t.playoffFormat == 'page' && finalQ.length >= 4) {
        await store.upsertMatch(
          makePlayoffMatch('qualifier1', 'Qualifier 1 (1st vs 2nd)', 1, finalQ[0], finalQ[1]),
        );
        await store.upsertMatch(
          makePlayoffMatch('eliminator', 'Eliminator (3rd vs 4th)', 1, finalQ[2], finalQ[3]),
        );
        await store.upsertMatch(
          makePlayoffMatch('qualifier2', 'Qualifier 2 (Q1 Loser vs Elim Winner)', 2, '', ''),
        );
        await store.upsertMatch(
          makePlayoffMatch('final', 'Grand Final', 3, '', ''),
        );
        changed = true;
        notes.add('Auto-scheduled IPL Page Playoffs & Grand Final');
      } else if ((t.playoffFormat == 'direct_final' || finalQ.length < 4) &&
          finalQ.length >= 2) {
        await store.upsertMatch(
          makePlayoffMatch('final', 'Grand Final (1st vs 2nd)', 1, finalQ[0], finalQ[1]),
        );
        changed = true;
        notes.add('Auto-scheduled Direct Grand Final');
      }

      sf1 = playoffByStage('semifinal1');
      sf2 = playoffByStage('semifinal2');
      q1 = playoffByStage('qualifier1');
      elim = playoffByStage('eliminator');
      q2 = playoffByStage('qualifier2');
      fin = playoffByStage('final');
    }

    // ---------- 4. Semifinal / Page TBA Slot Seeding ----------
    void seedSemi(Match? semi, String a, String b, String label) {
      if (semi == null || playoffStarted(semi)) return;
      if (semi.teamAId.isEmpty && a.isNotEmpty) {
        semi.teamAId = a;
        changed = true;
        notes.add('$label Team A: ${store.teamName(a)}');
      }
      if (semi.teamBId.isEmpty && b.isNotEmpty) {
        semi.teamBId = b;
        changed = true;
        notes.add('$label Team B: ${store.teamName(b)}');
      }
    }

    if (finalQ.length >= 4) {
      final sf1B = finalQ[3];
      final sf2A = t.groups.length == 2 ? finalQ[2] : finalQ[1];
      final sf2B = t.groups.length == 2 ? finalQ[1] : finalQ[2];
      seedSemi(sf1, finalQ[0], sf1B, 'Semi Final 1');
      seedSemi(sf2, sf2A, sf2B, 'Semi Final 2');
      seedSemi(q1, finalQ[0], finalQ[1], 'Qualifier 1');
      seedSemi(elim, finalQ[2], finalQ[3], 'Eliminator');
    }

    if (q2 != null && !playoffStarted(q2) && q1 != null && elim != null) {
      final q1Winner = _playoffAdvancingTeam(q1, finalQ);
      final elimWinner = _playoffAdvancingTeam(elim, finalQ);
      if ((q1.status == 'completed' || q1.status == 'noResult') &&
          q1Winner != null) {
        final q1Loser = q1Winner == q1.teamAId ? q1.teamBId : q1.teamAId;
        if (q2.teamAId.isEmpty && q1Loser.isNotEmpty) {
          q2.teamAId = q1Loser;
          changed = true;
          notes.add('Qualifier 2 Team A: ${store.teamName(q1Loser)}');
        }
      }
      if ((elim.status == 'completed' || elim.status == 'noResult') &&
          elimWinner != null) {
        if (q2.teamBId.isEmpty && elimWinner.isNotEmpty) {
          q2.teamBId = elimWinner;
          changed = true;
          notes.add('Qualifier 2 Team B: ${store.teamName(elimWinner)}');
        }
      }
    }
  }

  // ---------- 5. Grand-final assignment (supports completed & noResult) ----------
  void assignFinalist(Match? semi, bool toTeamA) {
    if (semi == null || fin == null) return;
    if (playoffStarted(fin)) return;
    final winner = _playoffAdvancingTeam(semi, finalQ);
    if (winner == null) return;
    if (toTeamA &&
        (fin.teamAId.isEmpty ||
            fin.teamAId == semi.teamAId ||
            fin.teamAId == semi.teamBId)) {
      if (fin.teamAId != winner) {
        fin.teamAId = winner;
        changed = true;
        notes.add('Grand Final Team A: ${store.teamName(winner)}');
      }
    }
    if (!toTeamA &&
        (fin.teamBId.isEmpty ||
            fin.teamBId == semi.teamAId ||
            fin.teamBId == semi.teamBId)) {
      if (fin.teamBId != winner) {
        fin.teamBId = winner;
        changed = true;
        notes.add('Grand Final Team B: ${store.teamName(winner)}');
      }
    }
    if (fin.teamAId.isNotEmpty && fin.teamBId.isNotEmpty) {
      fin.matchTitle =
          'Grand Final (${store.teamName(fin.teamAId)} vs ${store.teamName(fin.teamBId)})';
    }
  }

  if (q1 != null && q2 != null) {
    assignFinalist(q1, true);
    assignFinalist(q2, false);
  } else if (sf1 != null || sf2 != null) {
    assignFinalist(sf1, true);
    assignFinalist(sf2, false);
  } else if (fin != null && !playoffStarted(fin) && finalQ.length >= 2) {
    if (fin.teamAId.isEmpty && finalQ[0].isNotEmpty) {
      fin.teamAId = finalQ[0];
      changed = true;
      notes.add('Grand Final Team A (Seed 1): ${store.teamName(finalQ[0])}');
    }
    if (fin.teamBId.isEmpty && finalQ[1].isNotEmpty) {
      fin.teamBId = finalQ[1];
      changed = true;
      notes.add('Grand Final Team B (Seed 2): ${store.teamName(finalQ[1])}');
    }
  }

  // ---------- 6. Tournament Status & Champion Lifecycle ----------
  final refreshedMatches =
      store.matches.where((m) => m.tournamentId == tournamentId).toList();
  final anyStarted = refreshedMatches.any(
    (m) => m.status == 'live' || m.status == 'completed',
  );
  if (fin != null && fin.status == 'completed') {
    final champ = matchWinnerId(fin);
    if (champ != null && champ.isNotEmpty) {
      final runner = champ == fin.teamAId ? fin.teamBId : fin.teamAId;
      if (t.status != 'completed' ||
          t.championTeamId != champ ||
          t.runnerUpTeamId != runner) {
        t.status = 'completed';
        t.championTeamId = champ;
        t.runnerUpTeamId = runner;
        changed = true;
      }
    }
  } else if (t.format != 'Knockout' &&
      t.playoffFormat == 'none' &&
      finalized &&
      table.isNotEmpty) {
    final champ = table.first.teamId;
    final runner = table.length > 1 ? table[1].teamId : '';
    if (t.status != 'completed' ||
        t.championTeamId != champ ||
        t.runnerUpTeamId != runner) {
      t.status = 'completed';
      t.championTeamId = champ;
      t.runnerUpTeamId = runner;
      changed = true;
    }
  } else if (anyStarted && t.status == 'upcoming') {
    t.status = 'ongoing';
    changed = true;
  }

  // ---------- 7. Provisional qualifiers ----------
  List<String> provisional = [];
  if (t.format != 'Knockout' && !finalized) {
    provisional = guaranteedQualifiers(
      table,
      leagueMatchesOf(tournamentId, all),
      spots: spots,
      pointsPerWin: t.pointsPerWin,
    );
  }

  if (changed) await store.persist();
  return PlayoffUpdate(
    changed: changed,
    message: notes.isEmpty ? 'No playoff changes' : notes.join(' · '),
    finalQualifiers: t.qualificationFinalized ? t.qualifiedTeamIds : const [],
    provisionalQualifiers: provisional,
  );
}

/// Pure-Dart round-robin fixture generator for tournaments.
List<Match> generateRoundRobinFixtures({
  required String tournamentId,
  required List<String> teamIds,
  required int oversLimit,
  int ballsPerOver = 6,
  String venue = '',
  String ballType = 'Tennis Ball',
  DateTime? startDate,
  int matchesPerDay = 1,
  bool doubleRoundRobin = false,
  String groupId = '',
  String creatorId = '',
  String creatorName = '',
  String creatorCode = '',
}) {
  final teams = teamIds.toSet().where((id) => id.trim().isNotEmpty).toList();
  if (teams.length < 2) return [];
  final isOdd = teams.length % 2 != 0;
  if (isOdd) teams.add('__BYE__');

  final n = teams.length;
  final rounds = n - 1;
  final matchesPerRound = n ~/ 2;
  final fixtures = <Match>[];
  final currentDate = startDate ?? DateTime.now();
  final baseTs = DateTime.now().millisecondsSinceEpoch;
  var matchCounter = 0;

  for (var round = 0; round < rounds; round++) {
    for (var matchIdx = 0; matchIdx < matchesPerRound; matchIdx++) {
      final home = teams[matchIdx];
      final away = teams[n - 1 - matchIdx];

      if (home != '__BYE__' && away != '__BYE__') {
        final isEvenRound = round % 2 == 0;
        final teamA = isEvenRound ? home : away;
        final teamB = isEvenRound ? away : home;

        final fixtureDate =
            currentDate.add(Duration(days: matchCounter ~/ matchesPerDay));
        final titlePrefix = groupId.isNotEmpty ? '$groupId • ' : '';
        fixtures.add(
          Match(
            id: 'fix_${tournamentId}_${baseTs}_${++_fixtureSeq}',
            tournamentId: tournamentId,
            teamAId: teamA,
            teamBId: teamB,
            xiA: const [],
            xiB: const [],
            oversLimit: oversLimit,
            ballsPerOver: ballsPerOver,
            venue: venue,
            dateIso: fixtureDate.toIso8601String(),
            stage: 'league',
            groupId: groupId,
            matchTitle: '${titlePrefix}Match ${fixtures.length + 1}',
            ballType: ballType,
            status: 'upcoming',
            tossWinnerId: '',
            tossDecision: 'bat',
            creatorId: creatorId,
            creatorName: creatorName,
            creatorCode: creatorCode,
          ),
        );
        matchCounter++;
      }
    }

    final last = teams.removeLast();
    teams.insert(1, last);
  }

  if (doubleRoundRobin) {
    final firstLegCount = fixtures.length;
    for (var i = 0; i < firstLegCount; i++) {
      final leg1 = fixtures[i];
      final fixtureDate =
          currentDate.add(Duration(days: matchCounter ~/ matchesPerDay));
      final titlePrefix = groupId.isNotEmpty ? '$groupId • ' : '';
      fixtures.add(
        Match(
          id: 'fix_${tournamentId}_${baseTs}_${++_fixtureSeq}',
          tournamentId: tournamentId,
          teamAId: leg1.teamBId,
          teamBId: leg1.teamAId,
          xiA: const [],
          xiB: const [],
          oversLimit: oversLimit,
          ballsPerOver: ballsPerOver,
          venue: venue,
          dateIso: fixtureDate.toIso8601String(),
          stage: 'league',
          groupId: groupId,
          matchTitle: '${titlePrefix}Match ${fixtures.length + 1}',
          ballType: ballType,
          status: 'upcoming',
          tossWinnerId: '',
          tossDecision: 'bat',
          creatorId: creatorId,
          creatorName: creatorName,
          creatorCode: creatorCode,
        ),
      );
      matchCounter++;
    }
  }

  return fixtures;
}

/// Generates Round Robin fixtures for every group in [groups].
List<Match> generateGroupStageFixtures({
  required String tournamentId,
  required Map<String, List<String>> groups,
  required int oversLimit,
  int ballsPerOver = 6,
  String venue = '',
  String ballType = 'Tennis Ball',
  DateTime? startDate,
  int matchesPerDay = 1,
  bool doubleRoundRobin = false,
  String creatorId = '',
  String creatorName = '',
  String creatorCode = '',
}) {
  final all = <Match>[];
  var dayOffset = 0;
  final baseDate = startDate ?? DateTime.now();
  for (final entry in groups.entries) {
    final gFixtures = generateRoundRobinFixtures(
      tournamentId: tournamentId,
      teamIds: entry.value,
      oversLimit: oversLimit,
      ballsPerOver: ballsPerOver,
      venue: venue,
      ballType: ballType,
      startDate: baseDate.add(Duration(days: dayOffset)),
      matchesPerDay: matchesPerDay,
      doubleRoundRobin: doubleRoundRobin,
      groupId: entry.key,
      creatorId: creatorId,
      creatorName: creatorName,
      creatorCode: creatorCode,
    );
    all.addAll(gFixtures);
    dayOffset += gFixtures.length;
  }
  return all;
}

/// Generates a complete Single-Elimination Knockout Bracket for [teamIds].
/// Supports any team count >= 2 by padding to the next power of 2 (2, 4, 8, 16)
/// and automatically advancing top seeds that receive Round-1 Byes.
List<Match> generateKnockoutFixtures({
  required String tournamentId,
  required List<String> teamIds,
  required int oversLimit,
  int ballsPerOver = 6,
  String venue = '',
  String ballType = 'Tennis Ball',
  DateTime? startDate,
  String creatorId = '',
  String creatorName = '',
  String creatorCode = '',
}) {
  final teams = teamIds.toSet().where((id) => id.trim().isNotEmpty).toList();
  if (teams.length < 2) return [];

  var bracketSize = 2;
  while (bracketSize < teams.length) {
    bracketSize *= 2;
  }

  // Standard seeded pairing so Byes go to top seeds (1 vs N, 2 vs N-1...)
  final padded = List<String>.from(teams);
  while (padded.length < bracketSize) {
    padded.add('__BYE__');
  }

  final totalRounds = (bracketSize == 2)
      ? 1
      : (bracketSize == 4)
      ? 2
      : (bracketSize == 8)
      ? 3
      : 4;
  final baseDate = startDate ?? DateTime.now();
  final ts = DateTime.now().millisecondsSinceEpoch;
  final allMatches = <Match>[];

  String stageForRound(int roundIndexFromEnd, int matchIdx) {
    // roundIndexFromEnd: 0 = Final, 1 = SF, 2 = QF, 3 = R16
    switch (roundIndexFromEnd) {
      case 0:
        return 'final';
      case 1:
        return 'semifinal${matchIdx + 1}';
      case 2:
        return 'quarterfinal${matchIdx + 1}';
      default:
        return 'roundOf16_${matchIdx + 1}';
    }
  }

  String titleForRound(int roundIndexFromEnd, int matchIdx) {
    switch (roundIndexFromEnd) {
      case 0:
        return 'Grand Final';
      case 1:
        return 'Semi Final ${matchIdx + 1}';
      case 2:
        return 'Quarter Final ${matchIdx + 1}';
      default:
        return 'Round of 16 — Match ${matchIdx + 1}';
    }
  }

  // Build rounds from Final backwards or Round 1 forwards — build empty shells first
  final rounds = <List<Match>>[];
  for (var r = 0; r < totalRounds; r++) {
    final roundFromEnd = totalRounds - 1 - r;
    final count = bracketSize >> (r + 1);
    final roundMatches = <Match>[];
    for (var i = 0; i < count; i++) {
      final stage = stageForRound(roundFromEnd, i);
      roundMatches.add(
        Match(
          id: 'ko_${tournamentId}_${stage}_${ts}_${++_fixtureSeq}',
          tournamentId: tournamentId,
          teamAId: '',
          teamBId: '',
          xiA: const [],
          xiB: const [],
          oversLimit: oversLimit,
          ballsPerOver: ballsPerOver,
          venue: venue,
          dateIso: baseDate.add(Duration(days: r)).toIso8601String(),
          stage: stage,
          matchTitle: titleForRound(roundFromEnd, i),
          ballType: ballType,
          status: 'upcoming',
          tossWinnerId: '',
          tossDecision: 'bat',
          creatorId: creatorId,
          creatorName: creatorName,
          creatorCode: creatorCode,
        ),
      );
    }
    rounds.add(roundMatches);
  }

  // Wire nextMatchId and nextSlot between consecutive rounds
  for (var r = 0; r < totalRounds - 1; r++) {
    for (var i = 0; i < rounds[r].length; i++) {
      final nextMatch = rounds[r + 1][i ~/ 2];
      rounds[r][i].nextMatchId = nextMatch.id;
      rounds[r][i].nextSlot = (i % 2 == 0) ? 'A' : 'B';
    }
  }

  // Populate Round 1 pairings (top seed vs bottom seed) and auto-advance Byes
  final r1 = rounds[0];
  for (var i = 0; i < r1.length; i++) {
    final tA = padded[i];
    final tB = padded[bracketSize - 1 - i];
    if (tB == '__BYE__') {
      // Bye: tA advances straight into Round 2 (skip creating a dummy playable match)
      if (r1[i].nextMatchId.isNotEmpty) {
        final nextMatch = rounds[1][i ~/ 2];
        if (r1[i].nextSlot == 'A') {
          nextMatch.teamAId = tA;
        } else {
          nextMatch.teamBId = tA;
        }
      }
    } else {
      r1[i].teamAId = tA;
      r1[i].teamBId = tB;
      allMatches.add(r1[i]);
    }
  }

  for (var r = 1; r < totalRounds; r++) {
    allMatches.addAll(rounds[r]);
  }

  return allMatches;
}
