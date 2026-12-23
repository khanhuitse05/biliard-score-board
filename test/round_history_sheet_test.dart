import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:score_board/models/match.dart';
import 'package:score_board/models/player.dart';
import 'package:score_board/models/round.dart';
import 'package:score_board/widgets/round_history_sheet.dart';

const _screen = Size(844, 390);
final _start = DateTime(2026, 1, 1, 20);

/// Each round lists the points of [names] in order.
MatchModel _game(
  List<String> names,
  List<List<int>> rounds, {
  bool ended = false,
}) => MatchModel(
  id: 'game',
  createdAt: _start,
  endedAt: ended ? _start.add(const Duration(hours: 1)) : null,
  players: [
    for (final name in names) Player(id: name, name: name, color: Colors.blue),
  ],
  rounds: [
    for (final (i, points) in rounds.indexed)
      RoundModel(
        index: i + 1,
        createdAt: _start.add(Duration(minutes: i)),
        entries: [
          for (final (p, delta) in points.indexed)
            RoundEntry(playerId: names[p], delta: delta),
        ],
      ),
  ],
);

Future<void> _open(
  WidgetTester tester,
  MatchModel match, {
  void Function(MatchModel Function(MatchModel match) edit)? onEdit,
}) async {
  tester.view
    ..physicalSize = _screen
    ..devicePixelRatio = 1
    ..padding = const FakeViewPadding(left: 59, right: 59, bottom: 21);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => TextButton(
          onPressed: () => RoundHistorySheet.show(
            context,
            match: match,
            onShowDetails: () {},
            onEdit: onEdit,
          ),
          child: const Text('Open'),
        ),
      ),
    ),
  );
  await tester.tap(find.text('Open'));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('rounds are latest first, with points under each name', (
    tester,
  ) async {
    await _open(
      tester,
      _game(['Minh', 'Linh'], [
        [3, -3],
        [-5, 5],
        [],
      ]),
    );
    expect(find.text('2 played'), findsOneWidget);
    expect(
      tester.getCenter(find.text('20:01')).dy,
      lessThan(tester.getCenter(find.text('20:00')).dy),
    );
    // Within the column, since the dot moves the name off its center.
    expect(
      tester.getCenter(find.text('+3')).dx,
      closeTo(tester.getCenter(find.text('Minh')).dx, 20),
    );
    expect(
      tester.getCenter(find.text('+5')).dx,
      closeTo(tester.getCenter(find.text('Linh')).dx, 20),
    );
    // Short games leave the board in view.
    expect(tester.getTopLeft(find.text('Rounds')).dy, greaterThan(150));
  });

  testWidgets('the last round shows once the game has ended', (tester) async {
    const rounds = [
      [1, -1],
      [7, -7],
    ];
    await _open(tester, _game(['Minh', 'Linh'], rounds));
    expect(find.text('+1'), findsOneWidget);
    expect(find.text('+7'), findsNothing);
    await tester.tap(find.byTooltip('Close'));
    await tester.pumpAndSettle();

    await _open(tester, _game(['Minh', 'Linh'], rounds, ended: true));
    expect(find.text('+7'), findsOneWidget);
  });

  testWidgets('names stay on top while rounds scroll', (tester) async {
    await _open(
      tester,
      _game(['Minh', 'Linh'], [
        for (var i = 0; i < 40; i++) [1, -1],
        [],
      ]),
    );
    final before = tester.getTopLeft(find.text('Minh'));
    expect(find.text('20:00'), findsNothing);
    await tester.dragUntilVisible(
      find.text('20:00'),
      find.byType(ListView),
      const Offset(0, -200),
    );
    expect(tester.getTopLeft(find.text('Minh')), before);
  });

  testWidgets('more players than fit scroll sideways', (tester) async {
    final names = [for (var i = 1; i <= 12; i++) 'Player $i'];
    await _open(
      tester,
      _game(names, [
        [11, for (var i = 1; i < 12; i++) -1],
        [],
      ]),
    );
    expect(tester.takeException(), isNull);
    expect(tester.getTopLeft(find.text('Player 12')).dx, greaterThan(700));
    await tester.drag(find.text('+11'), const Offset(-600, 0));
    await tester.pumpAndSettle();
    expect(tester.getTopRight(find.text('Player 12')).dx, lessThan(785));
  });

  testWidgets('a game without played rounds says so', (tester) async {
    await _open(tester, _game(['Minh', 'Linh'], [[]]));
    expect(find.text('No rounds played yet'), findsOneWidget);
  });

  testWidgets('a finished round can be corrected, keeping its time', (
    tester,
  ) async {
    var match = _game(['Minh', 'Linh'], [
      [3, -3],
      [5, -5],
      [],
    ]);
    await _open(tester, match, onEdit: (edit) => match = edit(match));
    await tester.tap(find.text('+3'));
    await tester.pumpAndSettle();
    expect(find.text('Correct round 1'), findsOneWidget);

    FilledButton save() =>
        tester.widget(find.widgetWithText(FilledButton, 'Save'));
    expect(save().onPressed, isNull);
    await tester.tap(find.byTooltip('Minh plus 1'));
    await tester.pump();
    expect(find.text('Off by +1, must add up to 0'), findsOneWidget);
    expect(save().onPressed, isNull);
    await tester.tap(find.byTooltip('Linh minus 1'));
    await tester.pump();
    await tester.tap(find.text('Save'));
    await tester.pumpAndSettle();

    expect(match.scoreFor('Minh'), 9);
    expect(match.scoreFor('Linh'), -9);
    expect(match.rounds.first.createdAt, _start);
    // The list shows it right away.
    expect(find.text('+4'), findsOneWidget);
    expect(find.text('+3'), findsNothing);
  });

  testWidgets('dismissing a correction changes nothing', (tester) async {
    var edits = 0;
    final match = _game(['Minh', 'Linh'], [
      [3, -3],
      [],
    ]);
    await _open(tester, match, onEdit: (_) => edits++);
    await tester.tap(find.text('+3'));
    await tester.pumpAndSettle();
    await tester.tap(find.byTooltip('Minh plus 1'));
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(edits, 0);
    expect(find.text('+3'), findsOneWidget);
  });

  testWidgets('rounds of an ended game cannot be corrected', (tester) async {
    await _open(tester, _game(['Minh', 'Linh'], [[3, -3]], ended: true));
    expect(find.text('Tap a round to correct it'), findsNothing);
    await tester.tap(find.text('+3'));
    await tester.pumpAndSettle();
    expect(find.text('Correct round 1'), findsNothing);
  });

  testWidgets('correcting a round with many players fits a small screen', (
    tester,
  ) async {
    await _open(
      tester,
      _game([for (var i = 1; i <= 9; i++) 'Long name no. $i'], [
        [8, for (var i = 1; i < 9; i++) -1],
        [],
      ]),
      onEdit: (_) {},
    );
    await tester.tap(find.text('+8'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
    expect(find.text('Save').hitTestable(), findsOneWidget);
  });
}
