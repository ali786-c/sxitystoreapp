part of '../scorecard_screen.dart';

// ---------------- Super Stars tab ----------------

class _SuperStarEntry {
  final String playerId;
  final String name;
  final bool isTeamA;
  final double rating;
  final int runs;
  final int balls;
  final int fours;
  final int sixes;
  final int wickets;
  final int bowlBalls;
  final int bowlRuns;

  const _SuperStarEntry({
    required this.playerId,
    required this.name,
    required this.isTeamA,
    required this.rating,
    this.runs = 0,
    this.balls = 0,
    this.fours = 0,
    this.sixes = 0,
    this.wickets = 0,
    this.bowlBalls = 0,
    this.bowlRuns = 0,
  });
}

class _SuperStarsTab extends StatefulWidget {
  final Store store;
  final Match match;
  const _SuperStarsTab({required this.store, required this.match});

  @override
  State<_SuperStarsTab> createState() => _SuperStarsTabState();
}

class _SuperStarsTabState extends State<_SuperStarsTab> {
  // 0 = All Players, 1 = Team A, 2 = Team B
  int _filter = 0;

  Store get store => widget.store;
  Match get match => widget.match;

  List<_SuperStarEntry> _computeStars() {
    final teamAPlayers = <String>{...match.xiA};
    final teamBPlayers = <String>{...match.xiB};
    final tA = store.teamById(match.teamAId);
    final tB = store.teamById(match.teamBId);
    if (tA != null) teamAPlayers.addAll(tA.players.map((p) => p.id));
    if (tB != null) teamBPlayers.addAll(tB.players.map((p) => p.id));

    final runs = <String, int>{};
    final balls = <String, int>{};
    final fours = <String, int>{};
    final sixes = <String, int>{};
    final wkts = <String, int>{};
    final maidens = <String, int>{};
    final bowlBalls = <String, int>{};
    final bowlRuns = <String, int>{};
    final teamMap = <String, bool>{}; // true = Team A

    for (final inn in match.innings) {
      final battingIsA = inn.battingTeamId == match.teamAId;
      inn.batting.forEach((pid, f) {
        if (!f.batted) return;
        teamMap[pid] = battingIsA;
        runs[pid] = (runs[pid] ?? 0) + f.runs;
        balls[pid] = (balls[pid] ?? 0) + f.balls;
        fours[pid] = (fours[pid] ?? 0) + f.fours;
        sixes[pid] = (sixes[pid] ?? 0) + f.sixes;
      });
      inn.bowling.forEach((pid, f) {
        if (f.legalBalls == 0 && f.wides == 0 && f.noBalls == 0) return;
        teamMap[pid] = !battingIsA;
        wkts[pid] = (wkts[pid] ?? 0) + f.wickets;
        maidens[pid] = (maidens[pid] ?? 0) + f.maidens;
        bowlBalls[pid] = (bowlBalls[pid] ?? 0) + f.legalBalls;
        bowlRuns[pid] = (bowlRuns[pid] ?? 0) + f.runs;
      });
    }

    final allIds = <String>{...runs.keys, ...wkts.keys};
    final entries = <_SuperStarEntry>[];

    for (final pid in allIds) {
      final r = runs[pid] ?? 0;
      final b = balls[pid] ?? 0;
      final f4 = fours[pid] ?? 0;
      final s6 = sixes[pid] ?? 0;
      final w = wkts[pid] ?? 0;
      final md = maidens[pid] ?? 0;
      final bb = bowlBalls[pid] ?? 0;
      final br = bowlRuns[pid] ?? 0;

      // Cricket MVP rating calculation
      double pts = (r * 0.1) + (f4 * 0.15) + (s6 * 0.3) + (w * 1.4) + (md * 0.6);
      if (r >= 50) {
        pts += 1.5;
      } else if (r >= 30) {
        pts += 0.8;
      }
      if (pts < 0.5 && (b > 0 || bb > 0)) pts = 0.5;
      final rounded = double.parse(pts.toStringAsFixed(1));

      final isA = teamMap[pid] ??
          (teamAPlayers.contains(pid) ? true : !teamBPlayers.contains(pid));

      entries.add(_SuperStarEntry(
        playerId: pid,
        name: store.playerName(pid),
        isTeamA: isA,
        rating: rounded,
        runs: r,
        balls: b,
        fours: f4,
        sixes: s6,
        wickets: w,
        bowlBalls: bb,
        bowlRuns: br,
      ));
    }

    entries.sort((a, b) => b.rating.compareTo(a.rating));
    if (_filter == 1) return entries.where((e) => e.isTeamA).toList();
    if (_filter == 2) return entries.where((e) => !e.isTeamA).toList();
    return entries;
  }

  void _showInfoDialog() {
    showDialog(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: PitchTheme.cardBg,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        title: const Text(
          'Super Stars Rating',
          style: TextStyle(
            color: PitchTheme.slateHeading,
            fontWeight: FontWeight.w900,
          ),
        ),
        content: const Text(
          'Ratings are calculated live from match impact:\n\n'
          '• +0.1 per run, +0.15 per four, +0.3 per six\n'
          '• +0.8 bonus for 30+ runs, +1.5 for 50+ runs\n'
          '• +1.4 per wicket, +0.6 per maiden over',
          style: TextStyle(
            color: PitchTheme.slateSubdued,
            fontSize: 13,
            height: 1.5,
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Got it'),
          ),
        ],
      ),
    );
  }

  void _showPlayerBreakdown(_SuperStarEntry star) {
    final bpo = match.ballsPerOver > 0 ? match.ballsPerOver : 6;
    showModalBottomSheet(
      context: context,
      backgroundColor: PitchTheme.cardBg,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  SizedBox(
                    width: 44,
                    height: 44,
                    child: CustomPaint(
                      painter: _JerseyPainter(
                        primary: star.isTeamA
                            ? const Color(0xFFC62828)
                            : const Color(0xFF1565C0),
                        secondary: star.isTeamA
                            ? const Color(0xFF6A0F0F)
                            : const Color(0xFF0A2E66),
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          star.name,
                          style: const TextStyle(
                            fontSize: 17,
                            fontWeight: FontWeight.w900,
                            color: PitchTheme.slateHeading,
                          ),
                        ),
                        Text(
                          star.isTeamA
                              ? store.teamName(match.teamAId)
                              : store.teamName(match.teamBId),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: PitchTheme.slateSubdued,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                    decoration: BoxDecoration(
                      color: const Color(0xFF43A047),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          star.rating.toStringAsFixed(1),
                          style: const TextStyle(
                            color: Colors.white,
                            fontWeight: FontWeight.w900,
                            fontSize: 13,
                          ),
                        ),
                        const SizedBox(width: 3),
                        const Icon(Icons.star, size: 14, color: Color(0xFFFACC15)),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              if (star.balls > 0 || star.runs > 0)
                Text(
                  'Batting: ${star.runs} (${star.balls}) • 4s: ${star.fours} • 6s: ${star.sixes}',
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: PitchTheme.slateHeading,
                  ),
                ),
              if (star.bowlBalls > 0) ...[
                const SizedBox(height: 6),
                Text(
                  'Bowling: ${star.wickets}/${star.bowlRuns} (${star.bowlBalls ~/ bpo}.${star.bowlBalls % bpo} ov)',
                  style: const TextStyle(
                    fontSize: 13.5,
                    fontWeight: FontWeight.w700,
                    color: PitchTheme.slateHeading,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () {
                    Navigator.pop(ctx);
                    Navigator.push(
                      context,
                      MaterialPageRoute(
                        builder: (_) => ProfileScreen(
                          store: store,
                          playerId: star.playerId,
                          playerName: star.name,
                        ),
                      ),
                    );
                  },
                  child: const Text('View Full Profile'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final stars = _computeStars();
    final teamAName = store.teamName(match.teamAId).toUpperCase();
    final teamBName = store.teamName(match.teamBId).toUpperCase();

    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [Color(0xFF3E8E41), Color(0xFF2B6E2E)],
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
        ),
      ),
      child: CustomPaint(
        painter: const _CricketFieldPainter(),
        child: Column(
          children: [
            // ── Top Filter Pills ──
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
              child: Row(
                children: [
                  Expanded(
                    child: SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      physics: const BouncingScrollPhysics(),
                      child: Row(
                        children: [
                          _filterPill(
                            label: 'All Players',
                            selected: _filter == 0,
                            accentColor: null,
                            onTap: () => setState(() => _filter = 0),
                          ),
                          const SizedBox(width: 8),
                          _filterPill(
                            label: teamAName,
                            selected: _filter == 1,
                            accentColor: const Color(0xFFDC2626),
                            onTap: () => setState(() => _filter = 1),
                          ),
                          const SizedBox(width: 8),
                          _filterPill(
                            label: teamBName,
                            selected: _filter == 2,
                            accentColor: const Color(0xFF2563EB),
                            onTap: () => setState(() => _filter = 2),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            // ── Info icon top-right ──
            Align(
              alignment: Alignment.centerRight,
              child: Padding(
                padding: const EdgeInsets.only(right: 14, bottom: 2),
                child: InkWell(
                  onTap: _showInfoDialog,
                  borderRadius: BorderRadius.circular(14),
                  child: Icon(
                    Icons.info_outline,
                    size: 20,
                    color: Colors.white.withValues(alpha: 0.78),
                  ),
                ),
              ),
            ),

            // ── Pitch Formation Body ──
            Expanded(
              child: stars.isEmpty
                  ? Center(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 20,
                          vertical: 14,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.black.withValues(alpha: 0.35),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          _filter == 0
                              ? 'Score balls to unlock Super Stars on the pitch'
                              : 'No Super Stars yet for ${_filter == 1 ? teamAName : teamBName}',
                          textAlign: TextAlign.center,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    )
                  : SingleChildScrollView(
                      physics: const BouncingScrollPhysics(),
                      padding: const EdgeInsets.fromLTRB(20, 4, 20, 28),
                      child: Column(
                        children: [
                          // Row 1: #1 MVP centered with gold star
                          Center(
                            child: _jerseyNode(stars[0], isTopStar: true),
                          ),
                          if (stars.length > 1) ...[
                            const SizedBox(height: 18),
                            // Row 2+: 2-column formation rows
                            for (var i = 1; i < stars.length; i += 2) ...[
                              Row(
                                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                                children: [
                                  Expanded(
                                    child: Center(
                                      child: _jerseyNode(stars[i], isTopStar: false),
                                    ),
                                  ),
                                  const SizedBox(width: 12),
                                  if (i + 1 < stars.length)
                                    Expanded(
                                      child: Center(
                                        child: _jerseyNode(stars[i + 1], isTopStar: false),
                                      ),
                                    )
                                  else
                                    const Expanded(child: SizedBox.shrink()),
                                ],
                              ),
                              const SizedBox(height: 18),
                            ],
                          ],
                        ],
                      ),
                    ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _filterPill({
    required String label,
    required bool selected,
    required Color? accentColor,
    required VoidCallback onTap,
  }) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: selected
              ? Colors.white.withValues(alpha: 0.72)
              : const Color(0xFF1B4D20).withValues(alpha: 0.85),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: Colors.white.withValues(alpha: selected ? 0.85 : 0.25),
            width: 1,
          ),
        ),
        child: IntrinsicHeight(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (accentColor != null)
                Container(width: 5, color: accentColor),
              Padding(
                padding: EdgeInsets.symmetric(
                  horizontal: accentColor != null ? 10 : 14,
                  vertical: 7,
                ),
                child: Text(
                  label,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: selected ? const Color(0xFF0F172A) : Colors.white,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _jerseyNode(_SuperStarEntry star, {required bool isTopStar}) {
    final primary = star.isTeamA
        ? const Color(0xFFC62828) // Crimson Red Jersey
        : const Color(0xFF1565C0); // Royal Blue Jersey
    final secondary = star.isTeamA
        ? const Color(0xFF5D0A0A)
        : const Color(0xFF092A61);

    return InkWell(
      onTap: () => _showPlayerBreakdown(star),
      borderRadius: BorderRadius.circular(14),
      child: FittedBox(
        fit: BoxFit.scaleDown,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
          SizedBox(
            width: 112,
            height: 78,
            child: Stack(
              clipBehavior: Clip.none,
              alignment: Alignment.center,
              children: [
                SizedBox(
                  width: 74,
                  height: 74,
                  child: CustomPaint(
                    painter: _JerseyPainter(
                      primary: primary,
                      secondary: secondary,
                    ),
                  ),
                ),
                Positioned(
                  left: 4,
                  top: 4,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: const Color(0xFF4CAF50),
                      borderRadius: BorderRadius.circular(14),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.25),
                          blurRadius: 4,
                          offset: const Offset(0, 1.5),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          star.rating.toStringAsFixed(1),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 13,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        if (isTopStar) ...[
                          const SizedBox(width: 3),
                          const Icon(
                            Icons.star,
                            size: 14,
                            color: Color(0xFFFACC15),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Container(
            constraints: const BoxConstraints(minWidth: 96, maxWidth: 136),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: Colors.white.withValues(alpha: 0.16),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: Colors.white.withValues(alpha: 0.22),
                width: 0.8,
              ),
            ),
            child: Text(
              star.name,
              textAlign: TextAlign.center,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12.5,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
        ),
      ),
    );
  }
}

/// Draws the stadium mowed grass bands, oval 30-yard/boundary line, and center pitch
class _CricketFieldPainter extends CustomPainter {
  const _CricketFieldPainter();

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    // Subtle alternating mowed grass stripes
    final stripePaint = Paint()..color = Colors.white.withValues(alpha: 0.03);
    const stripeCount = 12;
    final stripeH = h / stripeCount;
    for (var i = 0; i < stripeCount; i += 2) {
      canvas.drawRect(Rect.fromLTWH(0, i * stripeH, w, stripeH), stripePaint);
    }

    // Oval boundary / inner circle
    final ovalRect = Rect.fromLTWH(w * 0.06, h * 0.07, w * 0.88, h * 0.86);
    final ovalPaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.24)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.4;
    canvas.drawRRect(
      RRect.fromRectAndRadius(ovalRect, Radius.circular(w * 0.44)),
      ovalPaint,
    );

    // Center rectangular cricket pitch
    final pitchW = (w * 0.19).clamp(58.0, 92.0);
    final pitchH = (h * 0.24).clamp(110.0, 170.0);
    final pitchRect = Rect.fromCenter(
      center: Offset(w * 0.5, h * 0.48),
      width: pitchW,
      height: pitchH,
    );
    canvas.drawRect(
      pitchRect,
      Paint()..color = Colors.white.withValues(alpha: 0.13),
    );

    // Subtle crease lines
    final creasePaint = Paint()
      ..color = Colors.white.withValues(alpha: 0.28)
      ..strokeWidth = 1.1;
    canvas.drawLine(
      Offset(pitchRect.left - 8, pitchRect.top + 14),
      Offset(pitchRect.right + 8, pitchRect.top + 14),
      creasePaint,
    );
    canvas.drawLine(
      Offset(pitchRect.left - 8, pitchRect.bottom - 14),
      Offset(pitchRect.right + 8, pitchRect.bottom - 14),
      creasePaint,
    );
  }

  @override
  bool shouldRepaint(covariant CustomPainter oldDelegate) => false;
}

/// Draws a realistic cricket jersey silhouette with vertical shading & collar
class _JerseyPainter extends CustomPainter {
  final Color primary;
  final Color secondary;

  const _JerseyPainter({required this.primary, required this.secondary});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final path = Path()
      // Left collar
      ..moveTo(w * 0.36, h * 0.08)
      ..quadraticBezierTo(w * 0.50, h * 0.16, w * 0.64, h * 0.08)
      // Right shoulder & sleeve
      ..lineTo(w * 0.78, h * 0.14)
      ..lineTo(w * 0.94, h * 0.36)
      ..lineTo(w * 0.80, h * 0.44)
      ..lineTo(w * 0.72, h * 0.34)
      // Right torso
      ..lineTo(w * 0.74, h * 0.92)
      ..lineTo(w * 0.26, h * 0.92)
      // Left torso
      ..lineTo(w * 0.28, h * 0.34)
      ..lineTo(w * 0.20, h * 0.44)
      ..lineTo(w * 0.06, h * 0.36)
      ..lineTo(w * 0.22, h * 0.14)
      ..close();

    canvas.drawShadow(path, Colors.black.withValues(alpha: 0.45), 4, true);

    final fillPaint = Paint()
      ..shader = LinearGradient(
        colors: [primary, secondary],
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
      ).createShader(Rect.fromLTWH(0, 0, w, h));
    canvas.drawPath(path, fillPaint);

    // Subtle vertical athletic jersey ribs
    canvas.save();
    canvas.clipPath(path);
    final ribPaint = Paint()
      ..color = Colors.black.withValues(alpha: 0.12)
      ..strokeWidth = 1.2;
    for (var x = w * 0.32; x <= w * 0.68; x += w * 0.06) {
      canvas.drawLine(Offset(x, h * 0.30), Offset(x, h * 0.90), ribPaint);
    }
    canvas.restore();

    // Crisp collar trim
    final collar = Path()
      ..moveTo(w * 0.36, h * 0.08)
      ..quadraticBezierTo(w * 0.50, h * 0.18, w * 0.64, h * 0.08);
    canvas.drawPath(
      collar,
      Paint()
        ..color = Colors.black.withValues(alpha: 0.35)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.0,
    );
  }

  @override
  bool shouldRepaint(covariant _JerseyPainter oldDelegate) =>
      oldDelegate.primary != primary || oldDelegate.secondary != secondary;
}

