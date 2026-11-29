# 60Score / STUMPS — Complete Tournament System Guide

This guide documents the full architecture, data models, competition formats, scheduling generators, points/NRR math, automatic playoff/bracket progression, UI screens, and verification suite of the **60Score / STUMPS** Tournament system.

---

## 1. Architecture Map & File Responsibilities

| Layer | File | Responsibility |
| :--- | :--- | :--- |
| **Models** | `cricket_scorer_app/lib/models/models.dart` | `Tournament` & `Match` schemas, JSON serialization, backward-compatible defaults. |
| **Points & NRR** | `cricket_scorer_app/lib/domain/scoring/scoring.dart` | `computePointsTable()`, ICC NRR calculation, Super Over winner (`superOverWinnerId()`), `computeResult()`. |
| **Tournament Engine** | `cricket_scorer_app/lib/domain/tournament/tournament_engine.dart` | Round-Robin, Group Stage, and Knockout Bracket generators; `groupPointsTables()`; `guaranteedQualifiers()`; `applyPlayoffUpdate()`. |
| **Tournament List & Wizard** | `cricket_scorer_app/lib/views/screens/tournament/tournaments_screen.dart` | Tournament list, search/filter, and `showTournamentEditDialog()` creation/edit wizard. |
| **Tournament Detail (6 Tabs)** | `cricket_scorer_app/lib/views/screens/tournament/tournament_detail_screen.dart` | Main 6-tab hub: Fixtures, Points Table, Bracket, Teams & Squads, Leaderboards, Overview & Rules. |
| **Bracket UI** | `cricket_scorer_app/lib/views/screens/tournament/tabs/bracket_tab.dart` | Visual Knockout / Playoff Bracket view (`R16 -> QF -> SF/Page -> Final`) + Champion banner. |
| **Stats Leaderboards** | `cricket_scorer_app/lib/views/screens/tournament/tournament_stats.dart` | Tournament-scoped player leaderboards (Most Runs, Wickets, Best Bowling, Fastest 50/100, etc.). |
| **Tests** | `cricket_scorer_app/test/tournament_playoff_auto_schedule_test.dart`<br/>`cricket_scorer_app/test/tournament_engine_overhaul_test.dart` | Automated tests for Semis, Page, Direct Final, Knockout Auto-Byes, 2 Groups, Washouts, Cancelled matches, and Legacy JSON. |

---

## 2. End-to-End Lifecycle Flow

```mermaid
flowchart TD
    A["1. Create Tournament<br/>(showTournamentEditDialog)"] -->|"Format: Round Robin / League+Playoffs / Knockout"| B["2. Generate Fixtures<br/>(_generateScheduleDialog)"]
    B -->|"Round Robin"| C1["generateRoundRobinFixtures()<br/>stage: 'league'"]
    B -->|"2 Groups (A & B)"| C2["generateGroupStageFixtures()<br/>stage: 'league', groupId: 'Group A/B'"]
    B -->|"Knockout"| C3["generateKnockoutFixtures()<br/>Auto-Byes + nextMatchId/nextSlot"]
    C1 --> D["3. Score Matches<br/>(ScoringScreen + SuperOverScreen)"]
    C2 --> D
    C3 --> D
    D -->|"Match Completed / noResult / cancelled"| E["4. applyPlayoffUpdate()"]
    E -->|"Knockout"| F1["Advance winner via nextMatchId & nextSlot"]
    E -->|"League / Groups"| F2["Compute Points & ICC NRR"]
    F2 -->|"Not all league matches done"| G1["Compute provisional Q badges<br/>(guaranteedQualifiers)"]
    F2 -->|"All league matches finalized"| G2["Lock qualifiedTeamIds & Auto-Create Playoffs"]
    G2 --> F1
    F1 -->|"Grand Final Completed (or Round Robin done)"| H["5. Tournament Completed<br/>status = 'completed', championTeamId, runnerUpTeamId"]
```

---

## 3. Data Models (`models.dart`)

### 3.1 `Tournament` Fields
- **Identity & Meta**: `id`, `name`, `venue`, `logoBase64`, `creatorId`, `ballType` (`Tennis Ball` / `Tape Ball` / `Leather Ball`), `oversLimit` (default `8`), `startDateIso`, `published`.
- **Competition Structure**:
  - `format`: `'Round Robin'`, `'League + Playoffs'`, or `'Knockout'`.
  - `playoffFormat`: `'semis'` (1v4, 2v3, Final), `'page'` (IPL: Q1, Elim, Q2, Final), `'direct_final'` (1v2), or `'none'` (Table topper wins / Knockout mode).
  - `groups`: `Map<String, List<String>>` (e.g. `{'Group A': [...], 'Group B': [...]}`). Empty map `{}` means a single flat league table.
  - `qualifiersCount`: `int` (`0` = auto-derived from `playoffFormat`: `2` for `direct_final`, `1` for `none`, `4` for `semis`/`page`).
- **Points Rules**:
  - `pointsPerWin` (default `2`), `pointsPerTie` (default `1`), `pointsPerNoResult` (default `1`).
- **Overrides & Qualification**:
  - `pointsAdjustments`, `pointsTableOverrides`, `playerStatsOverrides`, `overridesDeltaMigrated`.
  - `qualifiedTeamIds`, `qualificationFinalized`.
- **Lifecycle & Awards**:
  - `status`: `'upcoming'` | `'ongoing'` | `'completed'`.
  - `championTeamId`, `runnerUpTeamId`, `playerOfTournamentId`.

### 3.2 `Match` Tournament Fields
- `tournamentId`: Links match to its `Tournament`.
- `stage`: `'league'` (or `''` for legacy), `'roundOf16_i'`, `'quarterfinal_i'`, `'semifinal1'`, `'semifinal2'`, `'qualifier1'`, `'eliminator'`, `'qualifier2'`, `'final'`.
- `groupId`: Group name (`'Group A'`, `'Group B'`, or `''`).
- `nextMatchId` & `nextSlot` (`'A'` or `'B'`): Links Knockout bracket matches directly to the next round.
- `status`: `'upcoming'` | `'live'` | `'completed'` | `'noResult'` | `'cancelled'`.

---

## 4. Competition Formats & Fixture Generators

### 4.1 Round Robin (`generateRoundRobinFixtures`)
- Uses polygon rotation for `N` teams (adding a virtual `'__BYE__'` if `N` is odd).
- Supports **Single Round-Robin** and **Home & Away (Double Round-Robin)**.
- Generates unique IDs using a monotonic `_fixtureSeq` counter (`fix_<tid>_<ts>_<seq>`) so batch generation in the same millisecond never collides.

### 4.2 Multi-Group Stage (`generateGroupStageFixtures`)
- When `2 Groups (A & B)` is selected in `showTournamentEditDialog`, selected teams are split into `Group A` and `Group B`.
- Runs `generateRoundRobinFixtures` independently for each group, tagging every match with `groupId`.
- In `League + Playoffs` (`semis`), Group A and Group B feed **cross-group Semifinals**:
  - **SF1**: `Group A #1 vs Group B #2`
  - **SF2**: `Group B #1 vs Group A #2`

### 4.3 Single-Elimination Knockout (`generateKnockoutFixtures`)
- Supports any team count `>= 2`.
- Pads to the next power of 2 (`2, 4, 8, 16`).
- **Auto-Byes**: Top seeds paired against `'__BYE__'` automatically advance into Round 2 without creating dummy playable matches.
- **Bracket Linking**: Every match stores `nextMatchId` and `nextSlot` (`'A'` or `'B'`). When a match completes, `applyPlayoffUpdate()` places the winner into the next round's slot automatically.

---

## 5. Points Table, ICC NRR & Qualification Math

### 5.1 Points Calculation (`computePointsTable` in `scoring.dart`)
- Only processes matches where `stage == 'league' || stage.isEmpty` and `status == 'completed' || status == 'noResult'`.
- Playoff / Knockout matches and `superOverInnings` **never** enter league points or NRR.
- **Scoring**:
  - Win (including Super Over win): `+pointsPerWin` (default `2`)
  - Tie (without Super Over): `+pointsPerTie` (default `1`)
  - No Result (`noResult`): `+pointsPerNoResult` (default `1`)
- **ICC Standard NRR**:
  - Team bowled out before full overs: `ballsFor` / `ballsAgainst` uses full `oversLimit * ballsPerOver`.
  - Successful chase: uses actual `legalBalls` faced.
  - DLS rain-affected match: Team 1 is credited with `(target - 1)` runs off Team 2's allocated balls (`oversLimit * ballsPerOver`).
- **Sorting**: `Points` (desc) → `NRR` (desc) → `Wins` (desc).

### 5.2 Provisional Qualification (`guaranteedQualifiers`)
- Calculates each team's current points vs the maximum possible points (`current + pointsPerWin * remainingMatches`) of all rivals.
- A team gets a provisional `Q` badge only when fewer than `effectiveQualifiersCount(t)` rivals can strictly surpass its current points.

---

## 6. Playoff Progression & Edge-Case Rules (`applyPlayoffUpdate`)

1. **Knockout Bracket Advancement**: Iterates matches with `nextMatchId` & `nextSlot`, advancing `matchWinnerId(m)` (or higher seed on `noResult`) into the next round as long as the target match hasn't started (`live`/`completed`).
2. **League Finalization**: A league stage is finalized when every league match is `completed`, `noResult`, or `cancelled` (cancelled matches no longer deadlock playoffs).
3. **Auto-Create Playoffs**: Once finalized, if no playoff matches exist yet and `playoffFormat != 'none'`, creates:
   - `semis`: `semifinal1`, `semifinal2`, `final`
   - `page`: `qualifier1`, `eliminator`, `qualifier2`, `final`
   - `direct_final`: `final`
4. **Washout (`noResult`) Playoff Rule**: If a Semifinal, Qualifier, or Eliminator ends as `noResult`, `_playoffAdvancingTeam()` advances the **higher-ranked league seed** (from `qualifiedTeamIds`) instead of leaving the next round `TBD`.
5. **Reseed Guard**: Once any playoff match is `live` or `completed`, league corrections require explicit user confirmation (`force: true`) and never silently overwrite started playoffs.
6. **Champion Lifecycle**: When the Grand Final completes (or the final league match in `'none'` format completes), `applyPlayoffUpdate` sets `tournament.status = 'completed'`, `championTeamId`, and `runnerUpTeamId`.

---

## 7. Ownership & Publishing Rules

- **Strict Ownership (`isTournamentOwner`)**: Only the tournament creator (`tournament.creatorId == store.effectiveUserId`) can edit tournament settings, manage teams, edit points rows, generate schedules, or delete the tournament.
- **Manual Publishing**: Opening `TournamentDetailScreen` does **not** auto-publish private tournaments.

---

## 8. Verification Commands

Run static analysis and all unit/integration tests from `cricket_scorer_app/`:

```powershell
flutter analyze --no-pub lib/models/models.dart lib/domain/scoring/scoring.dart lib/domain/tournament/tournament_engine.dart lib/views/screens/tournament/tournaments_screen.dart lib/views/screens/tournament/tournament_detail_screen.dart
flutter test --no-pub test/logo_sync_test.dart test/scoring_test.dart test/scoring_hardening_test.dart test/tournament_playoff_auto_schedule_test.dart test/tournament_engine_overhaul_test.dart
```
