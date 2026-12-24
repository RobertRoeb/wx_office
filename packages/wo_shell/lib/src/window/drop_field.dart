// The field of the start page on which a file is dropped to open it.

import 'dart:async';

import 'package:wo_core/wo_core.dart';
import 'package:wx_dart/wx_dart.dart';

/// "Drop file here to open" with a dashed rectangle below it: a file dropped
/// on it from the desktop or a file manager is given to `onFile`. While a
/// file is over it, the rectangle is highlighted. Of several files the first
/// one is taken.
///
/// It is drawn in the colours of the sidebar it stands in, with the art
/// provider of the backstage.
///
/// ```dart
/// if (WxFileDropField.isSupported) {
///   WxFileDropField(sidebar, art: art, onFile: open);
/// }
/// ```
class WxFileDropField extends WxWindow {
  /// Creates the field.
  WxFileDropField(WxWindow parent, {required WxRibbonArtProvider art, required void Function(WxFileStoreFile file) onFile})
      : _art = art,
        _onFile = onFile,
        super(parent, -1, wxDefaultPosition, wxDefaultSize, wxBORDER_NONE) {
    setDropTarget(_target);
    bindPaintEvent(_onPaint);
    bindSizeEvent((WxSizeEvent event) {
      refresh();
      event.skip();
    });
    bindDropEnterEvent((_) => _highlight(true), -1);
    bindDropLeaveEvent((_) => _highlight(false), -1);
    bindDropDragOverEvent((WxDropEvent event) {
      // the file stays where it is
      event.setResult(wxDRAG_RESULT_COPY);
      _highlight(true);
    }, -1);
    bindDropDropEvent((_) => _highlight(false), -1);
    bindDropDataEvent(_onDropData, -1);
  }

  /// Whether files can be dropped from outside the program: not in wxDart
  /// Flutter, except in a browser.
  static bool get isSupported => !wxUsesFlutter() || wxIsWeb();

  final WxRibbonArtProvider _art;
  final void Function(WxFileStoreFile file) _onFile;
  final WxFileDataObject _files = WxFileDataObject();
  late final WxDropTarget _target = WxDropTarget(_files);
  bool _over = false;

  void _highlight(bool over) {
    if (over != _over) {
      _over = over;
      refresh();
    }
  }

  void _onDropData(WxDropEvent event) {
    if (!_target.getData()) {
      return;
    }
    final List<WxFileStoreFile> files = _files.getStoreFiles();
    if (files.isNotEmpty) {
      // after the drop: in wxDart Native the other program waits for its
      // end, and a dialog must not open during it
      Timer.run(() => _onFile(files.first));
    }
  }

  void _onPaint(WxPaintEvent event) {
    final WxPaintDC dc = WxPaintDC(this);
    final WxSize size = getClientSize();
    final WxColour background = _art.getColour(WxRibbonArt.tabCtrlBackgroundColour);
    dc.setPen(WxPen(background));
    dc.setBrush(WxBrush(background));
    dc.drawRectangle(0, 0, size.width, size.height);

    dc.setFont(getFont());
    dc.setTextForeground(_art.getColour(WxRibbonArt.tabLabelColour));
    final String text = woTr('Drop file here to open');
    final WxSize extent = dc.getTextExtent(text);
    dc.drawText(text, (size.width - extent.x) ~/ 2, 0);

    final int top = extent.y + fromDIP(8);
    final WxColour line = _art.getColour(_over ? WxRibbonArt.tabBorderColour : WxRibbonArt.tabLabelColour);
    dc.setPen(WxPen(line, width: _over ? 2 : 1, style: wxPENSTYLE_SHORT_DASH));
    dc.setBrush(WxBrush(_over ? _art.getColour(WxRibbonArt.buttonBarHoverBackgroundColour) : background));
    dc.drawRectangle(1, top, size.width - 2, size.height - top - 1);
  }
}
