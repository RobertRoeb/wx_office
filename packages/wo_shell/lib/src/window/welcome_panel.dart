// The welcome text of the start page, and the dialog with the licence and
// the contributors.

import 'package:wo_core/wo_core.dart';
import 'package:wx_dart/wx_dart.dart';

import '../art/welcome_picture.dart';

const String _wxOfficeUrl = 'https://github.com/RobertRoeb/wx_office';
const String _wxDartUrl = 'https://github.com/RobertRoeb/wx_dart';

// The space around the content, and the border of a dialog on a phone.
const int _border = 16;
const int _frame = 5;

/// The welcome text of the start page: picture, what wxoffice is, links and
/// the licence. It scrolls when it is higher than the room it has, and
/// wraps its text to its width (at most [maxWidth]).
///
/// ```dart
/// backstage.addItem(id, 'Start', page: WxWelcomePanel(backstage));
/// ```
class WxWelcomePanel extends WxScrolledWindow {
  /// Creates the panel.
  WxWelcomePanel(WxWindow parent) : super(parent, -1, style: wxBORDER_NONE) {
    setScrollRate(0, 10);
    _picture = WxStaticBitmap(this, -1, wxWelcomePicture(_width));
    _sizer.add(_picture, flag: wxLEFT | wxRIGHT | wxTOP, border: _border);
    _addText('WxOffice', heading: true);
    _addText(woTr('This is a proof of concept: keep a copy of your data.'));
    _addText(woTr('The goal is a word processor and a paint program that run in a browser and natively on the '
        'desktop, and that work on DOCX and PNG files without loss of data.'));
    _addText(woTr('Writer: new, open and save, text formatting, paragraph formatting, lists, copy and paste, '
        'drag and drop.'));
    _addText(woTr('Paint: new, open and save PNG images, lines and rectangles in colours and widths.'));
    _addText(woTr('This is free software, feel free to contribute. Have a look at the projects:'));
    final WxBoxSizer links = WxBoxSizer(wxHORIZONTAL);
    links.add(WxHyperlinkCtrl(this, -1, woTr('WxOffice on GitHub'), _wxOfficeUrl), flag: wxRIGHT, border: 24);
    links.add(WxHyperlinkCtrl(this, -1, woTr('wxDart on GitHub'), _wxDartUrl));
    _sizer.addSizer(links, flag: wxLEFT | wxRIGHT | wxTOP | wxBOTTOM, border: _border);
    setSizer(_sizer);
    fitInside();
    bindSizeEvent(_onSize);
  }

  /// The widest the text gets.
  static const int maxWidth = 560;

  int _width = 440;
  late final WxStaticBitmap _picture;
  final List<(WxStaticText, String)> _texts = <(WxStaticText, String)>[];
  final WxBoxSizer _sizer = WxBoxSizer(wxVERTICAL);

  void _addText(String text, {bool heading = false}) {
    final WxStaticText label = WxStaticText(this, -1, text);
    if (heading) {
      label.setFont(WxFont(16, weight: wxFONTWEIGHT_BOLD));
    }
    label.wrap(_width);
    _texts.add((label, text));
    _sizer.add(label, flag: wxLEFT | wxRIGHT | wxTOP, border: _border);
  }

  // the text follows the width of the panel (a phone, a narrow window)
  void _onSize(WxSizeEvent event) {
    event.skip();
    final int client = getClientSize().x;
    if (client <= 0) {
      return;
    }
    final int width = (client - 2 * _border - 20).clamp(200, maxWidth);
    if ((width - _width).abs() < 8) {
      return;
    }
    _width = width;
    final WxBitmapBundle picture = wxWelcomePicture(width);
    _picture.setBitmap(picture);
    // (the control would keep the size of the old picture)
    _picture.setMinSize(picture.getDefaultSize());
    for (final (WxStaticText label, String text) in _texts) {
      label.setLabel(text);
      label.wrap(width);
    }
    fitInside();
  }
}

/// Shows the licence and the contributors over [parent].
void woShowLicence(WxWindow parent) => _WxLicenceDialog(parent).showModal((int ret, Object? _) {});

class _WxLicenceDialog extends WxDialog {
  _WxLicenceDialog(WxWindow parent)
      : _width = _contentWidth(),
        super(parent, -1, woTr('Licence and contributors')) {
    _addText(woTr('Licence'), heading: true);
    _addText(woTr('WxOffice and wxDart are free software under the wxWindows Library Licence, version 3.1.'));
    _addLink(woTr('Text of the licence'), '$_wxOfficeUrl/blob/main/LICENSE');
    _addText(woTr('Contributors'), heading: true);
    _addText('Robert Roebling');
    _addLink(woTr('All contributors on GitHub'), '$_wxOfficeUrl/graphs/contributors');
    _sizer.addSizer(createStdDialogButtonSizer(wxOK), flag: wxEXPAND | wxALL, border: _border);
    setSizerAndFit(_sizer);
    centreOnParent();
  }

  // The width of the content: on a phone, where the dialog is as wide as the
  // screen, what the borders of the dialog and its content leave of it.
  static int _contentWidth() {
    const int width = 440;
    if (!wxTheApp.isTouch()) return width;
    // (wxDart Flutter may not know the size of the screen yet at the start)
    return (wxGetSystemSettings().getMetric(wxSYS_SCREEN_X) - 2 * (_border + _frame)).clamp(280, width);
  }

  final int _width;
  final WxBoxSizer _sizer = WxBoxSizer(wxVERTICAL);

  void _addText(String text, {bool heading = false}) {
    final WxStaticText label = WxStaticText(this, -1, text);
    if (heading) {
      label.setFont(WxFont(16, weight: wxFONTWEIGHT_BOLD));
    }
    label.wrap(_width);
    _sizer.add(label, flag: wxLEFT | wxRIGHT | wxTOP, border: _border);
  }

  void _addLink(String label, String url) {
    _sizer.add(WxHyperlinkCtrl(this, -1, label, url), flag: wxLEFT | wxRIGHT | wxTOP, border: _border);
  }
}
