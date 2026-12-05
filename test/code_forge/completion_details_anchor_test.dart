import 'dart:math';

import 'package:code_forge/code_forge/popup_layout.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

/// The completion list's documentation pane is anchored to the list, not to
/// the caret.
///
/// Both used to be anchored to the caret, which only agreed while neither was
/// clamped. A list taller than the room above the caret is pinned to the top of
/// the viewport and ends well short of it, and the pane -- bottom-aligned to
/// the caret -- floated at the list's foot, hundreds of pixels from the rows it
/// described.
void main() {
  const viewport = Size(800, 600);
  const listLeft = 460.0;
  const fontSize = 14.0;
  const bottomGap = 10.0;
  const gap = 10.0;

  const listKey = Key('list');
  const detailsKey = Key('details');

  /// Lays the pair out in a box the size of an editor viewport, with boxes
  /// standing in for the popups, and returns where they landed.
  ///
  /// [caretTop] is the top of the caret's line; [listSize] and [detailsSize]
  /// are the sizes their content asks for, which the delegate may cut down.
  Future<({Rect list, Rect? details})> pumpPair(
    WidgetTester tester, {
    required double caretTop,
    required bool listAboveCaret,
    required Size listSize,
    Size detailsSize = const Size(420, 40),
    CompletionDetailsSide? detailsSide = CompletionDetailsSide.left,
  }) async {
    // The same room code_area bounds the list by.
    final room = listAboveCaret
        ? caretTop - 10
        : viewport.height - caretTop - fontSize - bottomGap - 10;
    await tester.pumpWidget(
      Directionality(
        textDirection: TextDirection.ltr,
        child: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(
            width: viewport.width,
            height: viewport.height,
            child: CustomMultiChildLayout(
              delegate: CompletionPopupLayoutDelegate(
                list: AnchoredPopupLayoutDelegate(
                  anchorY: caretTop,
                  left: listLeft,
                  positionAbove: listAboveCaret,
                  gapBelow: fontSize + 10,
                  gapAbove: 10,
                  maxWidth: listSize.width,
                  minWidth: 70,
                  maxHeight: max(0.0, min(400.0, room)),
                ),
                detailsSide: detailsSide,
                detailsGap: gap,
                detailsMinWidth: 70,
                detailsMaxWidth: 420,
                detailsMaxHeight: 400,
                viewportHeight: viewport.height,
                bottomGap: bottomGap,
              ),
              children: [
                LayoutId(
                  id: CompletionPopupChild.list,
                  child: SizedBox(
                    key: listKey,
                    width: listSize.width,
                    height: listSize.height,
                  ),
                ),
                if (detailsSide != null)
                  LayoutId(
                    id: CompletionPopupChild.details,
                    child: SizedBox(
                      key: detailsKey,
                      width: detailsSize.width,
                      height: detailsSize.height,
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
    return (
      list: tester.getRect(find.byKey(listKey)),
      details: detailsSide == null
          ? null
          : tester.getRect(find.byKey(detailsKey)),
    );
  }

  Matcher near(double expected) => closeTo(expected, 0.01);

  testWidgets('documentation shares the top of a list pinned to the top', (
    tester,
  ) async {
    // The caret sits low in the editor, so a long list has to open above it
    // and is pinned to the viewport's top edge. A one-line pane used to land
    // at the caret instead -- at the list's foot, a whole list away from its
    // top.
    final rects = await pumpPair(
      tester,
      caretTop: 320,
      listAboveCaret: true,
      listSize: const Size(300, 400),
      detailsSize: const Size(420, 40),
    );

    expect(rects.list.top, 0);
    expect(rects.list.bottom, 310);
    expect(rects.details!.top, near(rects.list.top));
    // Within the list's own extent, not beyond its foot.
    expect(rects.details!.bottom, lessThanOrEqualTo(rects.list.bottom));
    // Flush with the list's left edge, one gap apart.
    expect(rects.details!.right, near(rects.list.left - gap));
  });

  testWidgets('documentation meets a list below the caret on its right', (
    tester,
  ) async {
    final rects = await pumpPair(
      tester,
      caretTop: 100,
      listAboveCaret: false,
      listSize: const Size(300, 120),
      detailsSide: CompletionDetailsSide.right,
    );

    expect(rects.list.top, near(100 + fontSize + 10));
    expect(rects.details!.top, near(rects.list.top));
    expect(rects.details!.left, near(rects.list.right + gap));
  });

  testWidgets('documentation is placed by its own width', (tester) async {
    // The pane may be narrower than the width it asks for. Its near edge is
    // what meets the list, so a narrow pane moves up to the list instead of
    // leaving its unused width as a gap.
    final rects = await pumpPair(
      tester,
      caretTop: 100,
      listAboveCaret: false,
      listSize: const Size(300, 120),
      detailsSize: const Size(200, 40),
    );

    expect(rects.details!.width, near(200));
    expect(rects.details!.right, near(rects.list.left - gap));
  });

  testWidgets(
    'taller documentation grows upwards past a list above the caret',
    (tester) async {
      // A pane taller than the list is bottom-aligned to it, so it grows away
      // from the caret line rather than across it.
      final rects = await pumpPair(
        tester,
        caretTop: 450,
        listAboveCaret: true,
        listSize: const Size(300, 120),
        detailsSize: const Size(420, 400),
      );

      expect(rects.list.top, near(450 - 10 - 120));
      expect(rects.details!.height, near(400));
      expect(rects.details!.bottom, near(rects.list.bottom));
      expect(rects.details!.top, near(rects.list.bottom - 400));
      expect(rects.details!.bottom, lessThanOrEqualTo(450));
    },
  );

  testWidgets(
    'taller documentation grows downwards past a list below the caret',
    (tester) async {
      // Below the caret there is room, so the pane keeps the list's top and
      // grows downwards -- away from the caret line, which is above.
      final rects = await pumpPair(
        tester,
        caretTop: 60,
        listAboveCaret: false,
        listSize: const Size(300, 120),
        detailsSize: const Size(420, 400),
      );

      final caretBottom = 60 + fontSize;
      expect(rects.list.top, near(60 + fontSize + 10));
      expect(rects.details!.top, near(rects.list.top));
      expect(rects.details!.height, near(400));
      expect(rects.details!.top, greaterThanOrEqualTo(caretBottom));
      // Inside the editor, above its bottom gap.
      expect(
        rects.details!.bottom,
        lessThanOrEqualTo(viewport.height - bottomGap),
      );
    },
  );

  testWidgets('documentation is capped to the room above the list', (
    tester,
  ) async {
    // Above the list's foot are 390 of the 400 the pane asks for. It is cut
    // to that and hangs from the list's foot, short of the caret line.
    final rects = await pumpPair(
      tester,
      caretTop: 400,
      listAboveCaret: true,
      listSize: const Size(300, 150),
      detailsSize: const Size(420, 400),
    );

    expect(rects.list.top, near(400 - 10 - 150));
    expect(rects.details!.height, near(390));
    expect(rects.details!.top, near(0));
    expect(rects.details!.bottom, near(rects.list.bottom));
    expect(rects.details!.bottom, lessThanOrEqualTo(400));
  });

  testWidgets('documentation is cut short rather than grown across the caret', (
    tester,
  ) async {
    // The list opened above a caret near the top of the editor, and the pane
    // is far taller than everything above the list. Under the list's foot
    // lies the caret's own line: the pane is cut to the room and scrolls
    // instead of growing down across it.
    final rects = await pumpPair(
      tester,
      caretTop: 150,
      listAboveCaret: true,
      listSize: const Size(300, 120),
      detailsSize: const Size(420, 400),
    );

    expect(rects.list.top, near(150 - 10 - 120));
    expect(rects.details!.height, near(140));
    // Still taller than the list, so it hangs from the list's foot and
    // reaches exactly as far up as the editor does.
    expect(rects.details!.bottom, near(rects.list.bottom));
    expect(rects.details!.top, near(0));
    expect(rects.details!.bottom, lessThanOrEqualTo(150));
  });

  testWidgets('documentation is cut short rather than grown past the editor', (
    tester,
  ) async {
    // The mirror case: the list opened below the caret, but under its top are
    // only 266 of the 400 the pane asks for. The pane is cut to the room and
    // stops at the editor's bottom edge instead of running off it.
    final rects = await pumpPair(
      tester,
      caretTop: 300,
      listAboveCaret: false,
      listSize: const Size(300, 120),
      detailsSize: const Size(420, 400),
    );

    expect(rects.list.top, near(300 + fontSize + 10));
    expect(rects.details!.height, near(266));
    expect(rects.details!.top, near(rects.list.top));
    expect(rects.details!.top, greaterThanOrEqualTo(300 + fontSize));
    expect(rects.details!.bottom, near(viewport.height - bottomGap));
  });

  testWidgets('without documentation the list opens as it does on its own', (
    tester,
  ) async {
    final rects = await pumpPair(
      tester,
      caretTop: 320,
      listAboveCaret: true,
      listSize: const Size(300, 400),
      detailsSide: null,
    );

    expect(tester.takeException(), isNull);
    expect(find.byKey(detailsKey), findsNothing);
    expect(rects.details, isNull);
    expect(rects.list, const Rect.fromLTWH(listLeft, 0, 300, 310));
  });

  testWidgets('documentation follows the list when the caret moves', (
    tester,
  ) async {
    final before = await pumpPair(
      tester,
      caretTop: 450,
      listAboveCaret: true,
      listSize: const Size(300, 120),
    );
    final after = await pumpPair(
      tester,
      caretTop: 200,
      listAboveCaret: true,
      listSize: const Size(300, 120),
    );

    expect(after.list.top, near(200 - 10 - 120));
    expect(after.details!.top, near(after.list.top));
    expect(after.details!.right, near(after.list.left - gap));
    // It moved with the list, by exactly as much.
    expect(
      before.details!.top - after.details!.top,
      near(before.list.top - after.list.top),
    );
  });
}
