import 'dart:math';

import 'package:flutter/rendering.dart';

/// Places an in-editor popup relative to an anchor line.
///
/// Every popup the editor hosts -- LSP hover, completion, code action and
/// signature help -- positions itself through this delegate, so they all
/// anchor the same way and cannot drift apart again.
///
/// Anchoring with `Positioned(bottom: ..)` is what these popups used to do, and
/// it was wrong. `Positioned` measures from the bottom of whatever box it is
/// laid out in, and a popup hosted in the root overlay sits in a box that is
/// taller than the editor viewport. Every pixel of that difference landed on
/// the popup's position, so flipping a popup above its anchor pushed it
/// hundreds of pixels down -- far enough to look like the editor itself had
/// scrolled away. Deriving the offset from the anchor plus the child's own
/// laid-out height keeps the popup glued to the anchor no matter how tall the
/// surrounding box is.
///
/// This is an internal CodeForge class and is intentionally not exported from
/// the package entrypoint.
class AnchoredPopupLayoutDelegate extends SingleChildLayoutDelegate {
  const AnchoredPopupLayoutDelegate({
    required this.anchorY,
    required this.left,
    required this.positionAbove,
    this.gapBelow = 0,
    this.gapAbove = 0,
    this.maxWidth,
    this.minWidth = 0,
    this.maxHeight,
  });

  /// Anchor line, in the editor viewport's coordinates.
  final double anchorY;

  /// Left edge of the popup, in the editor viewport's coordinates.
  ///
  /// Callers clamp this against the overlay bounds themselves, because the
  /// popup width is a caller decision.
  final double left;

  /// Whether the popup is shown above the anchor instead of below it.
  final bool positionAbove;

  /// Gap kept between the anchor and the popup when shown below it.
  ///
  /// Larger than [gapAbove] for a popup anchored to the caret's top edge: below
  /// the anchor the caret's own line is still there, so the popup has to clear
  /// the line height as well.
  final double gapBelow;

  /// Gap kept between the anchor and the popup when shown above it.
  final double gapAbove;

  /// Preferred popup width, or null to let the child size itself.
  final double? maxWidth;

  /// Minimum popup width, so a narrow popup does not collapse.
  final double minWidth;

  /// Upper bound on the popup height.
  ///
  /// Callers pass the room actually available on the chosen side of the
  /// anchor, so a popup that flipped above the anchor is never taller than the
  /// space it has.
  final double? maxHeight;

  @override
  BoxConstraints getConstraintsForChild(BoxConstraints constraints) {
    final child = constraints.loosen();
    return child.copyWith(
      minWidth: minWidth,
      maxWidth: maxWidth ?? child.maxWidth,
      maxHeight: maxHeight ?? child.maxHeight,
    );
  }

  @override
  Size getSize(BoxConstraints constraints) => constraints.biggest;

  @override
  Offset getPositionForChild(Size size, Size childSize) => Offset(
    left,
    // The vertical offset is derived from the anchor line alone. Deriving it
    // from `size.height` (the height of whatever box the popup happens to be
    // laid out in) instead inverts the relationship: the lower the anchor, the
    // higher the popup.
    positionAbove
        // Bottom edge sits `gapAbove` above the anchor line.
        ? max(0, anchorY - gapAbove - childSize.height)
        // Top edge sits `gapBelow` below the anchor line.
        //
        // Deliberately not clamped against `size.height - childSize.height`.
        // That clamp slid an over-tall popup up until its bottom met the box,
        // which put a completion list on top of the very caret line it was
        // anchored to. Callers bound the child with `maxHeight` derived from
        // the room on the chosen side, so the popup fits without any slide;
        // if one ever does not fit, overflowing the box is the lesser evil --
        // it never hides the line being edited.
        : anchorY + gapBelow,
  );

  @override
  bool shouldRelayout(AnchoredPopupLayoutDelegate oldDelegate) =>
      oldDelegate.anchorY != anchorY ||
      oldDelegate.left != left ||
      oldDelegate.positionAbove != positionAbove ||
      oldDelegate.gapBelow != gapBelow ||
      oldDelegate.gapAbove != gapAbove ||
      oldDelegate.maxWidth != maxWidth ||
      oldDelegate.minWidth != minWidth ||
      oldDelegate.maxHeight != maxHeight;
}

/// The children a [CompletionPopupLayoutDelegate] places, as [LayoutId]s.
enum CompletionPopupChild { list, details }

/// The side of the completion list that its documentation pane is laid out on.
enum CompletionDetailsSide { left, right }

/// Lays out the completion list and the documentation pane beside it as one
/// pair.
///
/// The list is anchored to the caret's line through [list] -- the very role
/// [AnchoredPopupLayoutDelegate] plays for a popup on its own. The pane is
/// anchored to the *list*: to the box it was laid out in, never to the caret.
///
/// Anchoring both to the caret only agreed with that while neither was
/// clamped. A list taller than the room above the caret is pinned to the top
/// of the viewport and ends well short of it, and a pane bottom-aligned to the
/// caret then floated at the list's foot, far from the rows it described. Tied
/// to the list instead, the pair reads as one widget wherever the caret is --
/// the rule VS Code's suggest widget follows:
///
/// - The pane keeps [detailsGap] from the list on [detailsSide]. Its near edge
///   is measured from the list once the pane is laid out, so it meets the list
///   however wide or narrow its content turned out.
/// - The pane's top is the list's top. Only a pane taller than the list is
///   moved: under a list that opened above the caret it hangs from the list's
///   bottom instead, so that it grows upwards, away from the caret line.
/// - Its height is bounded by the editor's room on the list's side away from
///   the caret -- down to [viewportHeight] less [bottomGap] for a list below
///   the caret, up to the top edge for a list above it -- and capped at
///   [detailsMaxHeight]. Cut short, the pane scrolls: it never grows across
///   the line being typed on. That is the one point it departs from VS Code,
///   whose pane grows over the cursor once its own side is too narrow.
///
/// This is an internal CodeForge class and is intentionally not exported from
/// the package entrypoint.
class CompletionPopupLayoutDelegate extends MultiChildLayoutDelegate {
  CompletionPopupLayoutDelegate({
    required this.list,
    required this.detailsSide,
    required this.detailsGap,
    required this.detailsMinWidth,
    required this.detailsMaxWidth,
    required this.detailsMaxHeight,
    required this.viewportHeight,
    required this.bottomGap,
  });

  /// Where and how the list opens, exactly as for a popup on its own.
  final AnchoredPopupLayoutDelegate list;

  /// Side of the list the pane opens on, or null when neither side has room.
  ///
  /// The caller builds no pane child then, and none is laid out here.
  final CompletionDetailsSide? detailsSide;

  /// Space kept between the pane and the list.
  ///
  /// They are two separate cards, so each keeps its rounded corners on the
  /// side they meet.
  final double detailsGap;

  /// Width bounds of the pane, between which its content decides.
  final double detailsMinWidth;
  final double detailsMaxWidth;

  /// Cap on the pane's height, before the editor's room narrows it further.
  final double detailsMaxHeight;

  /// Height of the editor viewport both popups are laid out in.
  final double viewportHeight;

  /// Space left free at the bottom of the viewport, below any popup.
  final double bottomGap;

  @override
  void performLayout(Size size) {
    // The two calls CustomSingleChildLayout makes for a popup on its own, so
    // the list opens exactly where it did before the pane was tied to it.
    final listSize = layoutChild(
      CompletionPopupChild.list,
      list.getConstraintsForChild(BoxConstraints.loose(size)),
    );
    final listOffset = list.getPositionForChild(size, listSize);
    positionChild(CompletionPopupChild.list, listOffset);

    final side = detailsSide;
    if (side == null || !hasChild(CompletionPopupChild.details)) return;

    // The room is the editor viewport's, as it is for the list -- but only the
    // part of it on the side of the list the caret is not on: under a list
    // that opened above the caret lies the caret's own line, and the pane
    // must not grow into it.
    final awayRoom = list.positionAbove
        ? listOffset.dy + listSize.height
        : max(0.0, viewportHeight - bottomGap - listOffset.dy);
    final detailsSize = layoutChild(
      CompletionPopupChild.details,
      BoxConstraints(
        minWidth: detailsMinWidth,
        maxWidth: detailsMaxWidth,
        maxHeight: min(detailsMaxHeight, awayRoom),
      ),
    );

    // A pane no taller than the list shares the list's top, whatever the
    // caret did to the list. A taller one hangs from the list's bottom when
    // the list opened above the caret, growing upwards and away from the
    // caret line. Below the caret the list's top already is the edge away
    // from the caret, so there is nothing to move.
    final height = detailsSize.height;
    final top = list.positionAbove && height > listSize.height
        ? awayRoom - height
        : listOffset.dy;
    final left = switch (side) {
      CompletionDetailsSide.right =>
        listOffset.dx + listSize.width + detailsGap,
      CompletionDetailsSide.left =>
        listOffset.dx - detailsSize.width - detailsGap,
    };
    positionChild(CompletionPopupChild.details, Offset(left, top));
  }

  @override
  bool shouldRelayout(CompletionPopupLayoutDelegate oldDelegate) =>
      list.shouldRelayout(oldDelegate.list) ||
      detailsSide != oldDelegate.detailsSide ||
      detailsGap != oldDelegate.detailsGap ||
      detailsMinWidth != oldDelegate.detailsMinWidth ||
      detailsMaxWidth != oldDelegate.detailsMaxWidth ||
      detailsMaxHeight != oldDelegate.detailsMaxHeight ||
      viewportHeight != oldDelegate.viewportHeight ||
      bottomGap != oldDelegate.bottomGap;
}
