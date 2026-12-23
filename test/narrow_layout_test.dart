import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:score_board/cubit/match_board_cubit.dart';
import 'package:score_board/screens/history_screen.dart';
import 'package:score_board/widgets/options_panel.dart';
import 'package:score_board/widgets/player_dialog.dart';
import 'package:score_board/widgets/round_history_sheet.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Nothing may overflow in a narrow iPad window or with large text. The font
/// used in tests is wider than the real one.
void main() {
  final pages = <String, Widget Function(MatchBoardCubit cubit)>{
    'history': (_) => const HistoryScreen(),
    'rounds': (cubit) => Scaffold(
      body: RoundHistorySheet(
        match: cubit.state.currentMatch!,
        onShowDetails: () {},
      ),
    ),
    'options': (_) => OptionsPanel(
      title: 'Race to 7',
      onAddPlayer: () {},
      onShowDetails: () {},
      onResetMatch: () {},
      onNewGame: () {},
      onShowHistory: () {},
      onShowLeaderboard: () {},
    ),
    'player': (cubit) => PlayerDialog(
      match: cubit.state.currentMatch!,
      player: cubit.state.currentMatch!.players.first,
      onSave: (_) {},
      onRemove: () {},
      onTogglePresence: (_) {},
      checkOutBlockedReason: 'Balance this round first',
    ),
  };

  for (final MapEntry(key: name, value: build) in pages.entries) {
    for (final (size, scale) in const [
      (Size(844, 390), 1.0),
      (Size(844, 390), 2.0),
      (Size(568, 320), 1.5),
      (Size(400, 700), 1.0),
      (Size(340, 700), 1.0),
      (Size(340, 700), 2.0),
    ]) {
      testWidgets('$name fits ${size.width} wide, text x$scale', (
        tester,
      ) async {
        SharedPreferences.setMockInitialValues({});
        tester.view
          ..physicalSize = size
          ..devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearAllTestValues);
        final cubit = MatchBoardCubit();
        addTearDown(cubit.close);
        await cubit.load();
        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider.value(value: cubit, child: build(cubit)),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
      });
    }
  }
}
