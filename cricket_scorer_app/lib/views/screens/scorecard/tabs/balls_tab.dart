part of '../scorecard_screen.dart';

// ---------------- Balls tab (commentary) ----------------

class _BallsTab extends StatefulWidget {
  final Store store;
  final Match match;
  final bool isScorer;
  const _BallsTab({
    required this.store,
    required this.match,
    this.isScorer = true,
  });

  @override
  State<_BallsTab> createState() => _BallsTabState();
}

class _BallsTabState extends State<_BallsTab> {
  int inningsIdx = 0;
  int? overIdx;

  Store get store => widget.store;
  Match get match => widget.match;
  String nameOf(String id) => store.playerName(id);

  @override
  Widget build(BuildContext context) {
    if (match.innings.isEmpty) {
      return const Center(
        child: Text(
          'No balls recorded yet.',
          style: TextStyle(color: PitchTheme.outline),
        ),
      );
    }
    if (inningsIdx >= match.innings.length) inningsIdx = 0;
    final inn = match.innings[inningsIdx];
    final bpo = inn.ballsPerOver;
    final totalOvers = inn.legalBalls == 0
        ? 0
        : ((inn.legalBalls - 1) ~/ bpo) + 1;
    final selOver =
        (overIdx == null || overIdx! >= totalOvers || overIdx! < 0)
            ? totalOvers - 1
            : overIdx!;

    var legalBefore = 0;
    final numbered = <_NumberedBall>[];
    for (final e in inn.events) {
      final overNo = legalBefore ~/ bpo;
      final ballNo = legalBefore % bpo + 1;
      numbered.add(_NumberedBall(e, overNo, ballNo));
      if (e.legalBall) legalBefore++;
    }
    final overEvents = numbered.where((n) => n.overNo == selOver).toList();

    return ListView(
      physics: const BouncingScrollPhysics(),
      padding: const EdgeInsets.all(16),
      children: [
        if (match.innings.length > 1)
          SegmentedButton<int>(
            segments: [
              for (var i = 0; i < match.innings.length; i++)
                ButtonSegment(
                  value: i,
                  label: Text('${i + 1}${i == 0 ? 'st' : 'nd'} Innings'),
                ),
            ],
            selected: {inningsIdx},
            onSelectionChanged: (s) => setState(() {
              inningsIdx = s.first;
              overIdx = null;
            }),
            style: ButtonStyle(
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
            ),
          )
        else
          Text(
            'Innings 1 - ${store.teamName(inn.battingTeamId)}',
            style: const TextStyle(
              fontSize: 16,
              fontWeight: FontWeight.w800,
              color: PitchTheme.onSurface,
            ),
          ),
        const SizedBox(height: 12),
        if (totalOvers > 0)
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: PitchTheme.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(16),
              boxShadow: PitchTheme.cardShadow,
              border: Border.all(color: PitchTheme.surfaceContainerLow),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Text(
                      'Over',
                      style: TextStyle(
                        color: PitchTheme.outline,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      decoration: BoxDecoration(
                        color: PitchTheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<int>(
                          value: selOver,
                          dropdownColor: PitchTheme.surfaceContainerLowest,
                          style: const TextStyle(
                            color: PitchTheme.onSurface,
                            fontWeight: FontWeight.w700,
                            fontSize: 13,
                          ),
                          items: [
                            for (var o = 0; o < totalOvers; o++)
                              DropdownMenuItem(
                                value: o,
                                child: Text('Over $o'),
                              ),
                          ],
                          onChanged: (v) => setState(() => overIdx = v),
                        ),
                      ),
                    ),
                    const Spacer(),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: PitchTheme.primaryContainer,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        '${inn.totalRuns}/${inn.wickets} (${oversText(inn.legalBalls, bpo)})',
                        style: const TextStyle(
                          color: PitchTheme.tertiaryFixed,
                          fontWeight: FontWeight.w900,
                          fontSize: 13,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [for (final n in overEvents) _ballChip(n.event)],
                ),
              ],
            ),
          ),
        const SizedBox(height: 10),
        if (widget.isScorer)
          const Text(
            'Tap a ball to edit or delete it (later balls are replayed).',
            style: TextStyle(color: PitchTheme.outline, fontSize: 11),
          )
        else
          const Text(
            'Ball-by-ball commentary and timeline feed.',
            style: TextStyle(color: PitchTheme.outline, fontSize: 11),
          ),
        const SizedBox(height: 12),
        const Text(
          'Commentary',
          style: TextStyle(
            fontSize: 15,
            fontWeight: FontWeight.w800,
            color: PitchTheme.primary,
          ),
        ),
        const SizedBox(height: 8),
        for (final (idx, n) in numbered.indexed.toList().reversed)
          _commentaryRow(n, idx, inningsIdx),
        const SizedBox(height: 24),
      ],
    );
  }

  Widget _ballChip(BallEvent e) {
    final bool outlined = e.extraType == 'wide' || e.extraType == 'noBall';
    final Color fill;
    final Color textColor;
    if (e.isWicket) {
      fill = PitchTheme.error;
      textColor = Colors.white;
    } else if (outlined) {
      fill = Colors.transparent;
      textColor = PitchTheme.secondary;
    } else if (e.batRuns == 6) {
      fill = PitchTheme.primary;
      textColor = Colors.white;
    } else if (e.batRuns == 4) {
      fill = PitchTheme.secondary;
      textColor = Colors.white;
    } else {
      fill = PitchTheme.surfaceContainerLow;
      textColor = PitchTheme.onSurface;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: BorderRadius.circular(12),
        border: outlined ? Border.all(color: PitchTheme.secondary) : null,
      ),
      child: Text(
        e.display,
        style: TextStyle(
          fontSize: 12,
          fontWeight: FontWeight.w800,
          color: textColor,
        ),
      ),
    );
  }

  Widget _commentaryRow(_NumberedBall n, int eventIdx, int innIdx) {
    final e = n.event;
    return InkWell(
      onTap: widget.isScorer ? () => _editBall(innIdx, eventIdx) : null,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 4),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            SizedBox(
              width: 38,
              child: Text(
                '${n.overNo}.${n.ballNo}',
                style: const TextStyle(
                  color: PitchTheme.outline,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            _ballChip(e),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    '${_first(nameOf(e.bowlerId))} to ${_first(nameOf(e.strikerId))}',
                    style: const TextStyle(
                      fontWeight: FontWeight.w800,
                      fontSize: 13,
                      color: PitchTheme.onSurface,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    _commentaryText(e),
                    style: const TextStyle(
                      color: PitchTheme.onSurfaceVariant,
                      fontSize: 12,
                    ),
                  ),
                ],
              ),
            ),
            if (widget.isScorer)
              const Icon(
                Icons.edit_outlined,
                size: 16,
                color: PitchTheme.outlineVariant,
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _editBall(int innIdx, int eventIdx) async {
    final inn = match.innings[innIdx];
    if (eventIdx < 0 || eventIdx >= inn.events.length) return;
    final result = await showDialog<_BallEditResult>(
      context: context,
      builder: (_) => _BallEditDialog(
        inn: inn,
        event: inn.events[eventIdx],
        nameOf: nameOf,
      ),
    );
    if (result == null || !mounted) return;
    final edited = List.of(inn.events);
    if (result.delete) {
      edited.removeAt(eventIdx);
    } else {
      edited[eventIdx] = result.event;
    }
    final replayed = replayInningsBalls(inn, edited);
    if (replayed == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'This edit cannot be replayed (it breaks the recorded '
            'balls) — nothing was changed.',
          ),
        ),
      );
      return;
    }
    if (match.status == 'completed' && !replayed.isComplete) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'This edit would reopen a completed innings — refused. '
            'Nothing was changed.',
          ),
        ),
      );
      return;
    }
    final origResult = match.resultText.isNotEmpty
        ? match.resultText
        : computeResult(match, store.teamName);
    final origWinner = _winnerOf(origResult);
    final origTarget2 =
        match.innings.length > 1 ? match.innings[1].target : 0;
    final origResultText = match.resultText;
    match.innings[innIdx] = replayed;
    if (innIdx == 0 && match.innings.length > 1) {
      if (origTarget2 == inn.totalRuns + 1 || origTarget2 == 0) {
        match.innings[1].target = replayed.totalRuns + 1;
      }
    }
    final newResult = computeResult(match, store.teamName);
    final newWinner = _winnerOf(newResult);
    if (match.status == 'completed' &&
        origWinner != null &&
        newWinner != null &&
        origWinner != newWinner) {
      final confirm = await showDialog<bool>(
        context: context,
        builder: (c) => AlertDialog(
          backgroundColor: PitchTheme.surfaceContainerLowest,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          title: const Text(
            'Change match winner?',
            style: TextStyle(
              color: PitchTheme.onSurface,
              fontWeight: FontWeight.w800,
            ),
          ),
          content: Text(
            'This edit changes the match winner from '
            '${store.teamName(origWinner)} to ${store.teamName(newWinner)}.\n\n'
            'Do you want to confirm this scorebook correction? '
            'Tournament standings and playoffs will be updated.',
            style: const TextStyle(color: PitchTheme.onSurfaceVariant),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(c, false),
              child: const Text('Cancel', style: TextStyle(color: PitchTheme.outline)),
            ),
            FilledButton(
              style: FilledButton.styleFrom(
                backgroundColor: PitchTheme.primary,
                foregroundColor: Colors.white,
              ),
              onPressed: () => Navigator.pop(c, true),
              child: const Text('Confirm change'),
            ),
          ],
        ),
      );
      if (confirm != true) {
        match.innings[innIdx] = inn;
        if (innIdx == 0 && match.innings.length > 1) {
          match.innings[1].target = origTarget2;
        }
        return;
      }
    }
    if (match.status == 'completed') match.resultText = newResult;
    final saved = await store.persistMatchesOnly();
    if (!saved) {
      match.innings[innIdx] = inn;
      if (innIdx == 0 && match.innings.length > 1) {
        match.innings[1].target = origTarget2;
      }
      match.resultText = origResultText;
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Ball edit could not be saved — try again.'),
        ),
      );
      return;
    }
    if (mounted) setState(() {});
  }

  String? _winnerOf(String result) {
    if (result.contains(' won by ')) {
      return result.split(' won by ').first.trim();
    }
    final lower = result.toLowerCase();
    if (lower.contains('tied') || lower == 'tie') return 'tie';
    return null;
  }

  String _first(String name) => name.split(' ').first;

  String _commentaryText(BallEvent e) {
    final batter = _first(nameOf(e.strikerId));
    if (e.isWicket) {
      String tail;
      switch (e.wicketType) {
        case 'bowled':
          tail = 'Bowled him! $batter departs.';
          break;
        case 'caught':
          tail = 'Caught! ${_first(nameOf(e.fielderId))} takes it.';
          break;
        case 'lbw':
          tail = 'LBW! Big appeal and the finger goes up.';
          break;
        case 'stumped':
          tail = 'Stumped! Beaten in the flight.';
          break;
        case 'runOut':
          tail = 'Run out! Sharp work in the field.';
          break;
        case 'hitWicket':
          tail = 'Hit wicket! Unlucky for $batter.';
          break;
        default:
          tail = 'Wicket falls.';
      }
      if (e.batRuns > 0) tail += ' ${e.batRuns} run(s) completed.';
      return tail;
    }
    switch (e.extraType) {
      case 'wide':
        return e.extraRuns > 0
            ? 'Wide, plus ${e.extraRuns} extra.'
            : 'Wide ball.';
      case 'noBall':
        return e.batRuns > 0
            ? 'No ball, ${e.batRuns} off the bat.'
            : 'No ball.';
      case 'bye':
        return '${e.batRuns} bye(s).';
      case 'legBye':
        return '${e.batRuns} leg bye(s).';
    }
    switch (e.batRuns) {
      case 6:
        return "Huge. It's a six!";
      case 4:
        return 'Cracked away for four.';
      case 0:
        return 'Dot ball.';
      case 1:
        return 'One run.';
      case 2:
        return 'Two runs.';
      case 3:
        return 'Three runs.';
      default:
        return '${e.batRuns} runs.';
    }
  }
}

class _BallEditResult {
  final BallEvent event;
  final bool delete;
  const _BallEditResult({required this.event, this.delete = false});
}

class _BallEditDialog extends StatefulWidget {
  final InningsState inn;
  final BallEvent event;
  final String Function(String) nameOf;
  const _BallEditDialog({
    required this.inn,
    required this.event,
    required this.nameOf,
  });

  @override
  State<_BallEditDialog> createState() => _BallEditDialogState();
}

class _BallEditDialogState extends State<_BallEditDialog> {
  static const _extraLabels = {
    'none': 'No extra',
    'wide': 'Wide',
    'noBall': 'No ball',
    'bye': 'Bye',
    'legBye': 'Leg bye',
  };
  static const _wicketLabels = {
    'bowled': 'Bowled',
    'caught': 'Caught',
    'lbw': 'LBW',
    'stumped': 'Stumped',
    'hitWicket': 'Hit wicket',
    'runOut': 'Run out',
    'mankad': 'Mankad',
    'retiredOut': 'Retired out',
    'obstructing': 'Obstructing',
    'hitTwice': 'Hit twice',
    'timedOut': 'Timed out',
  };

  static List<String> _allowedWickets(String extraType) {
    switch (extraType) {
      case 'noBall':
        return ['runOut', 'retiredOut', 'obstructing'];
      case 'wide':
        return ['stumped', 'runOut'];
      case 'bye':
      case 'legBye':
        return ['runOut'];
      default:
        return [
          'bowled',
          'caught',
          'lbw',
          'stumped',
          'hitWicket',
          'runOut',
          'mankad',
          'retiredOut',
          'obstructing',
          'hitTwice',
          'timedOut',
        ];
    }
  }

  late String _extraType;
  late TextEditingController _runs;
  late String _wicketType;
  late String _outPlayerId;
  late String _fielderId;

  @override
  void initState() {
    super.initState();
    final e = widget.event;
    _extraType = e.extraType;
    _runs = TextEditingController(
      text: '${_extraType == 'wide' ? e.extraRuns : e.batRuns}',
    );
    _wicketType = e.isWicket ? e.wicketType : '';
    _outPlayerId = e.outPlayerId.isNotEmpty ? e.outPlayerId : e.strikerId;
    _fielderId = e.fielderId.isNotEmpty ? e.fielderId : e.bowlerId;
  }

  @override
  void dispose() {
    _runs.dispose();
    super.dispose();
  }

  bool get _hasWicket => _wicketType.isNotEmpty;

  void _onExtraChanged(String? v) {
    if (v == null) return;
    setState(() {
      _extraType = v == 'none' ? '' : v;
      if (_hasWicket && !_allowedWickets(_extraType).contains(_wicketType)) {
        _wicketType = '';
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final inn = widget.inn;
    final runsLabel = _extraType == 'wide'
        ? 'Extra runs (beyond wide penalty)'
        : _extraType == 'noBall'
            ? 'Runs off bat'
            : _extraType == 'bye' || _extraType == 'legBye'
                ? 'Bye runs'
                : 'Runs';
    return AlertDialog(
      backgroundColor: PitchTheme.surfaceContainerLowest,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      title: const Text(
        'Edit ball',
        style: TextStyle(
          color: PitchTheme.onSurface,
          fontWeight: FontWeight.w800,
        ),
      ),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Extra',
                style: TextStyle(
                  color: PitchTheme.outline,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: PitchTheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(8),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _extraType.isEmpty ? 'none' : _extraType,
                  isExpanded: true,
                  dropdownColor: PitchTheme.surfaceContainerLowest,
                  style: const TextStyle(
                    color: PitchTheme.onSurface,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                  items: _extraLabels.entries
                      .map((e) => DropdownMenuItem(
                            value: e.key,
                            child: Text(e.value),
                          ))
                      .toList(),
                  onChanged: _onExtraChanged,
                ),
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: _runs,
              decoration: InputDecoration(
                labelText: runsLabel,
                labelStyle: const TextStyle(color: PitchTheme.outline),
                filled: true,
                fillColor: PitchTheme.surfaceContainerLow,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(8),
                  borderSide: BorderSide.none,
                ),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
              ),
              keyboardType: TextInputType.number,
            ),
            const SizedBox(height: 12),
            const Align(
              alignment: Alignment.centerLeft,
              child: Text(
                'Wicket',
                style: TextStyle(
                  color: PitchTheme.outline,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10),
              decoration: BoxDecoration(
                color: PitchTheme.surfaceContainerLow,
                borderRadius: BorderRadius.circular(8),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String>(
                  value: _wicketType,
                  isExpanded: true,
                  dropdownColor: PitchTheme.surfaceContainerLowest,
                  style: const TextStyle(
                    color: PitchTheme.onSurface,
                    fontWeight: FontWeight.w600,
                    fontSize: 13,
                  ),
                  items: [
                    const DropdownMenuItem(
                      value: '',
                      child: Text('No wicket'),
                    ),
                    ..._allowedWickets(_extraType).map((w) => DropdownMenuItem(
                          value: w,
                          child: Text(_wicketLabels[w] ?? w),
                        )),
                  ],
                  onChanged: (v) => setState(() => _wicketType = v ?? ''),
                ),
              ),
            ),
            if (_hasWicket) ...[
              const SizedBox(height: 12),
              const Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Who is out?',
                  style: TextStyle(
                    color: PitchTheme.outline,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: PitchTheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: inn.battingXI.contains(_outPlayerId)
                        ? _outPlayerId
                        : null,
                    hint: const Text('Select player'),
                    isExpanded: true,
                    dropdownColor: PitchTheme.surfaceContainerLowest,
                    style: const TextStyle(
                      color: PitchTheme.onSurface,
                      fontWeight: FontWeight.w600,
                      fontSize: 13,
                    ),
                    items: inn.battingXI
                        .map((id) => DropdownMenuItem(
                              value: id,
                              child: Text(widget.nameOf(id)),
                            ))
                        .toList(),
                    onChanged: (v) =>
                        setState(() => _outPlayerId = v ?? _outPlayerId),
                  ),
                ),
              ),
              if (_wicketType != 'mankad') ...[
                const SizedBox(height: 12),
                const Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Fielder',
                    style: TextStyle(
                      color: PitchTheme.outline,
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                  decoration: BoxDecoration(
                    color: PitchTheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: DropdownButtonHideUnderline(
                    child: DropdownButton<String>(
                      value: inn.bowlingXI.contains(_fielderId)
                          ? _fielderId
                          : null,
                      hint: const Text('Select player'),
                      isExpanded: true,
                      dropdownColor: PitchTheme.surfaceContainerLowest,
                      style: const TextStyle(
                        color: PitchTheme.onSurface,
                        fontWeight: FontWeight.w600,
                        fontSize: 13,
                      ),
                      items: inn.bowlingXI
                          .map((id) => DropdownMenuItem(
                                value: id,
                                child: Text(widget.nameOf(id)),
                              ))
                          .toList(),
                      onChanged: (v) =>
                          setState(() => _fielderId = v ?? _fielderId),
                    ),
                  ),
                ),
              ],
            ],
            const SizedBox(height: 12),
            const Text(
              'Later balls are replayed from their recorded context, '
              'so totals, figures and fall of wickets follow this edit.',
              style: TextStyle(color: PitchTheme.outline, fontSize: 11),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () async {
            final confirm = await showDialog<bool>(
              context: context,
              builder: (_) => AlertDialog(
                backgroundColor: PitchTheme.surfaceContainerLowest,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
                title: const Text(
                  'Delete ball?',
                  style: TextStyle(
                    color: PitchTheme.onSurface,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                content: const Text(
                  'This ball is removed and later balls are replayed. '
                  'This cannot be undone.',
                  style: TextStyle(color: PitchTheme.onSurfaceVariant),
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context, false),
                    child: const Text(
                      'Cancel',
                      style: TextStyle(color: PitchTheme.outline),
                    ),
                  ),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: PitchTheme.error,
                      foregroundColor: Colors.white,
                    ),
                    onPressed: () => Navigator.pop(context, true),
                    child: const Text('Delete'),
                  ),
                ],
              ),
            );
            if (confirm == true && context.mounted) {
              Navigator.pop(
                context,
                _BallEditResult(event: widget.event, delete: true),
              );
            }
          },
          child: const Text(
            'Delete ball',
            style: TextStyle(color: PitchTheme.error, fontWeight: FontWeight.w700),
          ),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text(
            'Cancel',
            style: TextStyle(color: PitchTheme.outline, fontWeight: FontWeight.w600),
          ),
        ),
        FilledButton(
          style: FilledButton.styleFrom(
            backgroundColor: PitchTheme.primary,
            foregroundColor: Colors.white,
          ),
          onPressed: () {
            final runs = int.tryParse(_runs.text.trim()) ?? 0;
            final e = widget.event;
            Navigator.pop(
              context,
              _BallEditResult(
                event: BallEvent(
                  strikerId: e.strikerId,
                  nonStrikerId: e.nonStrikerId,
                  bowlerId: e.bowlerId,
                  extraType: _extraType,
                  batRuns: _extraType == 'wide' ? 0 : runs,
                  extraRuns: _extraType == 'wide' ? runs : 0,
                  isWicket: _hasWicket,
                  wicketType: _wicketType,
                  outPlayerId: _hasWicket ? _outPlayerId : '',
                  fielderId: _hasWicket ? _fielderId : '',
                  zone: e.zone,
                  shotX: e.shotX,
                  shotY: e.shotY,
                  totalRuns: 0,
                  legalBall: false,
                ),
              ),
            );
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _NumberedBall {
  final BallEvent event;
  final int overNo;
  final int ballNo;
  _NumberedBall(this.event, this.overNo, this.ballNo);
}

