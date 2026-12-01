import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:cricket_scorer_app/domain/scoring/scoring.dart';
import 'package:cricket_scorer_app/domain/tournament/tournament_engine.dart';
import 'package:cricket_scorer_app/models/models.dart';
import 'package:cricket_scorer_app/services/storage/store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });

  void finishMatch(
    Match m, {
    required int runsA,
    required int runsB,
    required Store store,
  }) {
    m.status = 'completed';
    m.tossWinnerId = m.teamAId;
    m.tossDecision = 'bat';
    final i1 = InningsState(
      battingTeamId: m.teamAId,
      bowlingTeamId: m.teamBId,
      battingXI: const [],
      bowlingXI: const [],
      oversLimit: m.oversLimit,
      ballsPerOver: m.ballsPerOver,
    )
      ..totalRuns = runsA
      ..wickets = 2
      ..legalBalls = m.oversLimit * m.ballsPerOver;
    final i2 = InningsState(
      battingTeamId: m.teamBId,
      bowlingTeamId: m.teamAId,
      battingXI: const [],
      bowlingXI: const [],
      oversLimit: m.oversLimit,
      ballsPerOver: m.ballsPerOver,
    )
      ..totalRuns = runsB
      ..wickets = 4
      ..target = runsA + 1
      ..legalBalls = m.oversLimit * m.ballsPerOver;
    m.innings = [i1, i2];
    computeResult(m, store.teamName);
  }

  group('Tournament Architecture Overhaul Tests', () {
    test('Knockout bracket pads 5 teams to 8 with Auto-Byes and progresses to Champion', () async {
      final store = Store();
      await store.load();
      final teamIds = ['t1', 't2', 't3', 't4', 't5'];
      for (final id in teamIds) {
        await store.upsertTeam(Team(id: id, name: 'Team $id'));
      }
      final t = Tournament(
        id: 'ko_5',
        name: '5-Team Knockout',
        teamIds: teamIds,
        format: 'Knockout',
        playoffFormat: 'none',
        oversLimit: 8,
      );
      await store.upsertTournament(t);

      final fixtures = generateKnockoutFixtures(
        tournamentId: t.id,
        teamIds: teamIds,
        oversLimit: 8,
      );
      // 5 teams -> bracket 8 -> 1 QF (t4 vs t5), 2 SFs (with t1,t2,t3 auto-byed), 1 Final = 4 matches
      expect(fixtures.length, 4);
      for (final f in fixtures) {
        await store.upsertMatch(f);
      }

      final qf = fixtures.firstWhere((m) => m.stage.startsWith('quarterfinal'));
      expect({qf.teamAId, qf.teamBId}, {'t4', 't5'});

      // Complete QF: t4 wins -> advances to SF
      finishMatch(qf, runsA: 80, runsB: 60, store: store);
      await applyPlayoffUpdate(store, t.id);

      final sf1 = fixtures.firstWhere((m) => m.stage == 'semifinal1');
      final sf2 = fixtures.firstWhere((m) => m.stage == 'semifinal2');
      expect({sf1.teamAId, sf1.teamBId, sf2.teamAId, sf2.teamBId}.contains('t4'), isTrue);

      // Complete both SFs -> Final populated -> Complete Final -> Champion set
      finishMatch(sf1, runsA: 90, runsB: 70, store: store);
      finishMatch(sf2, runsA: 85, runsB: 80, store: store);
      await applyPlayoffUpdate(store, t.id);

      final fin = fixtures.firstWhere((m) => m.stage == 'final');
      expect(fin.teamAId.isNotEmpty && fin.teamBId.isNotEmpty, isTrue);

      finishMatch(fin, runsA: 100, runsB: 95, store: store);
      await applyPlayoffUpdate(store, t.id);
      expect(t.status, 'completed');
      expect(t.championTeamId, fin.teamAId);
      expect(t.runnerUpTeamId, fin.teamBId);
    });

    test('Multi-group (Group A & B) generates per-group tables & cross-group Semifinals (A1 vs B2)', () async {
      final store = Store();
      await store.load();
      final teamIds = ['a1', 'a2', 'b1', 'b2'];
      for (final id in teamIds) {
        await store.upsertTeam(Team(id: id, name: id.toUpperCase()));
      }
      final t = Tournament(
        id: 'grp_t',
        name: '2-Group Cup',
        teamIds: teamIds,
        format: 'League + Playoffs',
        playoffFormat: 'semis',
        groups: {
          'Group A': ['a1', 'a2'],
          'Group B': ['b1', 'b2'],
        },
        pointsPerWin: 3,
        oversLimit: 8,
      );
      await store.upsertTournament(t);

      final fixtures = generateGroupStageFixtures(
        tournamentId: t.id,
        groups: t.groups,
        oversLimit: 8,
      );
      expect(fixtures.length, 2);
      for (final f in fixtures) {
        await store.upsertMatch(f);
      }

      // a1 beats a2, b1 beats b2
      finishMatch(fixtures[0], runsA: 100, runsB: 80, store: store);
      finishMatch(fixtures[1], runsA: 90, runsB: 70, store: store);

      final tables = groupPointsTables(t, store.matches);
      expect(tables['Group A']!.first.teamId, 'a1');
      expect(tables['Group A']!.first.points, 3); // Custom 3 pts for win!
      expect(tables['Group B']!.first.teamId, 'b1');
      expect(tables['Group B']!.first.points, 3);

      await applyPlayoffUpdate(store, t.id);
      final playoffs = playoffMatchesOf(t.id, store.matches);
      final sf1 = playoffs.firstWhere((m) => m.stage == 'semifinal1');
      final sf2 = playoffs.firstWhere((m) => m.stage == 'semifinal2');
      // Cross-group: A1 vs B2, B1 vs A2
      expect({sf1.teamAId, sf1.teamBId}, {'a1', 'b2'});
      expect({sf2.teamAId, sf2.teamBId}, {'b1', 'a2'});
    });

    test('Cancelled league match does not deadlock playoffs & washed-out SF advances higher seed', () async {
      final store = Store();
      await store.load();
      final teamIds = ['t1', 't2', 't3', 't4'];
      for (final id in teamIds) {
        await store.upsertTeam(Team(id: id, name: id));
      }
      final t = Tournament(
        id: 'edge_t',
        name: 'Edge Case Cup',
        teamIds: teamIds,
        format: 'League + Playoffs',
        playoffFormat: 'semis',
        oversLimit: 8,
      );
      await store.upsertTournament(t);

      final fixtures = generateRoundRobinFixtures(
        tournamentId: t.id,
        teamIds: teamIds,
        oversLimit: 8,
      );
      for (final f in fixtures) {
        await store.upsertMatch(f);
      }
      // Complete 5 matches, cancel the 6th
      for (var i = 0; i < 5; i++) {
        finishMatch(fixtures[i], runsA: 100 - i * 5, runsB: 70, store: store);
      }
      fixtures[5].status = 'cancelled';

      await applyPlayoffUpdate(store, t.id);
      final playoffs = playoffMatchesOf(t.id, store.matches);
      expect(playoffs.length, 3); // SF1, SF2, Final created despite cancelled match!

      final sf1 = playoffs.firstWhere((m) => m.stage == 'semifinal1');
      final sf2 = playoffs.firstWhere((m) => m.stage == 'semifinal2');
      // SF1 washed out (noResult) -> higher league seed (t.qualifiedTeamIds[0]) advances!
      sf1.status = 'noResult';
      finishMatch(sf2, runsA: 90, runsB: 80, store: store);
      await applyPlayoffUpdate(store, t.id);

      final fin = playoffs.firstWhere((m) => m.stage == 'final');
      expect(fin.teamAId.isNotEmpty, isTrue);
      expect(fin.teamBId.isNotEmpty, isTrue);
    });

    test('3-Group tournament with 4 playoff spots qualifies A1, B1, C1 plus best runner-up', () async {
      final store = Store();
      await store.load();
      final teamIds = ['a1', 'a2', 'b1', 'b2', 'c1', 'c2'];
      for (final id in teamIds) {
        await store.upsertTeam(Team(id: id, name: id.toUpperCase()));
      }
      final t = Tournament(
        id: 'grp3_t',
        name: '3-Group Cup',
        teamIds: teamIds,
        format: 'League + Playoffs',
        playoffFormat: 'semis',
        groups: {
          'Group A': ['a1', 'a2'],
          'Group B': ['b1', 'b2'],
          'Group C': ['c1', 'c2'],
        },
        oversLimit: 8,
      );
      await store.upsertTournament(t);

      final fixtures = generateGroupStageFixtures(
        tournamentId: t.id,
        groups: t.groups,
        oversLimit: 8,
      );
      expect(fixtures.length, 3);
      for (final f in fixtures) {
        await store.upsertMatch(f);
      }

      // Group A: a1 beats a2 by 10 runs
      finishMatch(fixtures[0], runsA: 80, runsB: 70, store: store);
      // Group B: b1 beats b2 by 5 runs
      finishMatch(fixtures[1], runsA: 75, runsB: 70, store: store);
      // Group C: c1 beats c2 by 40 runs (c2 is worst NRR, a2 is best runner-up? Actually b2 has -0.625, a2 has -1.25 -> b2 is best runner-up!)
      finishMatch(fixtures[2], runsA: 110, runsB: 70, store: store);

      await applyPlayoffUpdate(store, t.id);
      expect(t.qualificationFinalized, isTrue);
      expect(t.qualifiedTeamIds.length, 4);
      // Must include all 3 group winners: a1, b1, c1, plus best runner-up b2!
      expect(t.qualifiedTeamIds.toSet(), {'a1', 'b1', 'c1', 'b2'});
    });

    test('Legacy Tournament & Match JSON decodes cleanly with safe defaults', () {
      final t = Tournament.fromJson({'id': 'old_t', 'name': 'Legacy Cup'});
      expect(t.groups, isEmpty);
      expect(t.pointsPerWin, 2);
      expect(t.status, 'upcoming');

      final m = Match.fromJson({'id': 'old_m', 'teamAId': 'a', 'teamBId': 'b'});
      expect(m.groupId, '');
      expect(m.nextMatchId, '');
      expect(m.nextSlot, '');
    });
  });
}
