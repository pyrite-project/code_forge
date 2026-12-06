import 'package:code_forge/code_forge.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// Touch-gesture tests for the context menu.
///
/// Touch input has no right button, so the editor opens the menu from two
/// different gestures: a long press selects the word and opens the menu when
/// the finger lifts, while a double tap only selects the word. These tests
/// drive real pointer events so the timer and the double-tap recognizer
/// compete the way they do on a device instead of being mocked away.
///
/// The test binding reports Android by default, which is the platform the
/// editor reads as "mobile", so no platform override is needed here. The
/// desktop path (right click, double click) is covered by
/// `click_selection_test.dart`.

const String _text = 'alpha beta gamma\ndelta epsilon';

void main() {
  setUpAll(() async {
    // The controller's text buffer is the Rust rope; without the runtime the
    // whole suite is unrunnable rather than silently green.
    await RustLib.init();
  });

  late CodeForgeController controller;
  var pumps = 0;

  setUp(() {
    controller = CodeForgeController();
    controller.text = _text;
    addTearDown(controller.dispose);
  });

  Future<void> pumpEditor(WidgetTester tester) async {
    // A fresh key per pump gives the editor fresh click tracking so the
    // calibration taps below cannot leak into the gesture under test.
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 800,
              height: 600,
              child: CodeForge(key: ValueKey(pumps++), controller: controller),
            ),
          ),
        ),
      ),
    );
    // The blinking caret animates forever, so settle never returns; fixed
    // pumps match the fake clock the timing below is measured against.
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));
  }

  String selectedText() {
    final selection = controller.selection;
    return controller.text.substring(selection.start, selection.end);
  }

  /// Finds the horizontal offset at which a single tap lands inside [word].
  ///
  /// Every probe starts from a collapsed caret at 0. Without that reset a
  /// probe landing inside the word a previous pair selected would be read as
  /// "tap inside the selection", which reopens the menu and never collapses,
  /// so the scan would drift past [word] without ever seeing a plain tap.
  Future<double> dxOfWord(WidgetTester tester, String word) async {
    await pumpEditor(tester);
    final origin = tester.getTopLeft(find.byType(CodeForge));
    final start = _text.indexOf(word);
    final end = start + word.length;
    for (var dx = 4.0; dx < 700; dx += 2) {
      controller.selection = const TextSelection.collapsed(offset: 0);
      final gesture = await tester.startGesture(origin + Offset(dx, 10));
      await gesture.up();
      await tester.pump(const Duration(milliseconds: 120));
      final selection = controller.selection;
      if (selection.isCollapsed &&
          selection.baseOffset >= start &&
          selection.baseOffset < end) {
        // Let an unresolved first tap expire while this editor is still
        // mounted. Replacing the widget with that tap still pending disposes
        // the recognizer mid-pair, and its reset taps the already-detached
        // editor.
        await tester.pump(const Duration(milliseconds: 400));
        return dx;
      }
    }
    throw StateError('no touch position resolved to a tap on "$word"');
  }

  /// Editor position for a tap that lands on [word] of the first line, on a
  /// freshly pumped editor so calibration leaves no state behind.
  Future<Offset> positionOn(WidgetTester tester, double dx) async {
    await pumpEditor(tester);
    return tester.getTopLeft(find.byType(CodeForge)) + Offset(dx, 10);
  }

  /// The built-in mobile menu is the only [TextSelectionToolbar] the editor
  /// renders; while the menu is closed the builder returns a shrink box.
  Finder contextMenu() => find.byType(TextSelectionToolbar);

  testWidgets('a touch double tap selects the word without opening the menu', (
    tester,
  ) async {
    final dx = await dxOfWord(tester, 'beta');
    final position = await positionOn(tester, dx);

    await tester.tapAt(position);
    await tester.pump(const Duration(milliseconds: 120));
    await tester.tapAt(position);
    await tester.pump(const Duration(milliseconds: 120));

    expect(selectedText(), 'beta');
    expect(contextMenu(), findsNothing);

    // Past the 500 ms long-press threshold: a double tap must not leave a
    // timer behind that later pops the menu the user never asked for.
    await tester.pump(const Duration(milliseconds: 700));
    expect(contextMenu(), findsNothing);
    expect(selectedText(), 'beta');
  });

  testWidgets('a touch long press opens the menu when the finger lifts', (
    tester,
  ) async {
    final dx = await dxOfWord(tester, 'beta');
    final position = await positionOn(tester, dx);

    final gesture = await tester.startGesture(position);
    // Cross the 500 ms threshold: the editor selects the word and flags the
    // selection as long-press so the pointer-up knows to show the menu.
    await tester.pump(const Duration(milliseconds: 600));
    expect(selectedText(), 'beta');
    expect(contextMenu(), findsNothing);

    await gesture.up();
    // One frame runs the pointer-up handler and its post-frame menu request,
    // the next rebuilds the listenable that carries the toolbar into the tree.
    await tester.pump();
    await tester.pump();

    expect(contextMenu(), findsOneWidget);
    expect(selectedText(), 'beta');

    // Showing the menu starts a one-shot visibility timer; drain it so the
    // binding does not report a pending timer when the tree is torn down.
    await tester.pump(const Duration(seconds: 1));
  });

  testWidgets('dragging after a long press keeps the word and still shows the '
      'menu on release', (tester) async {
    final dx = await dxOfWord(tester, 'beta');
    final position = await positionOn(tester, dx);

    final gesture = await tester.startGesture(position);
    await tester.pump(const Duration(milliseconds: 600));

    // Jitter past the 10 px drag threshold: a long press has already chosen
    // its word, so the move must neither start a drag selection nor collapse
    // the selection the menu will anchor to.
    await gesture.moveBy(const Offset(24, 0));
    await tester.pump(const Duration(milliseconds: 16));
    await gesture.moveBy(const Offset(24, 0));
    await tester.pump(const Duration(milliseconds: 16));

    await gesture.up();
    await tester.pump();
    await tester.pump();

    expect(selectedText(), 'beta');
    expect(contextMenu(), findsOneWidget);

    await tester.pump(const Duration(seconds: 1));
  });
}
