// The welcome text of the start page, and the dialog with the licence and
// the contributors.

import 'package:wo_core/wo_core.dart';
import 'package:wx_dart/wx_dart.dart';

import '../art/welcome_picture.dart';
import '../ribbon/main_ribbon.dart' show wxInterfaceFont;

const String _wxOfficeUrl = 'https://github.com/RobertRoeb/wx_office';
// How to get the desktop versions: a section of the README.
const String _desktopUrl = '$_wxOfficeUrl#desktop-versions';
const String _wxDartUrl = 'https://github.com/RobertRoeb/wx_dart';

// The space around the content, and the border of a dialog on a phone.
const int _border = 16;
const int _frame = 5;

/// The welcome text of the start page: picture, what wxoffice is, links and
/// the licence. It scrolls when it is higher than the room it has, and
/// wraps its text to its width (at most [maxWidth]).
///
/// The text on AI agents depends on the port: they work only in the desktop
/// versions, to which the web version and the ones for phones refer.
///
/// ```dart
/// backstage.addItem(id, 'Start', page: WxWelcomePanel(backstage));
/// ```
class WxWelcomePanel extends WxScrolledWindow {
  /// Creates the panel.
  WxWelcomePanel(WxWindow parent) : super(parent, -1, style: wxBORDER_NONE|wxVSCROLL) {
    _picture = WxStaticBitmap(this, -1, wxWelcomePicture(_width));
    _sizer.add(_picture, flag: wxALIGN_CENTER_HORIZONTAL| wxLEFT | wxRIGHT | wxTOP, border: _border);
    _addText('WxOffice (project Dartagnan)', heading: true);
    _addText(woTr('WxOffice Writer is a word processor that creates, reads, edits and saves MS Office files (*.docx) '
                  'without loss of data.'));
    _addText(woTr('WxOffice Paint edits images (*.png), WxOffice Draw edits drawings (*.svg). Both also open the '
                  'pictures and drawings in a document.'));
    if (wxIsWeb() && !wxTheApp.isTouch()) {
      _addText(woTr("All your data is kept in your browser - nothing gets sent to any server. "
      "When you close a file without saving or discarding, a backup copy is kept in your browser's "
      "storage (until the browser deletes it) to prevent accidental data loss."
      ));
    }
    if (wxTheApp.isTouch()) {
     _addText(woTr('Go to the hamburger menu in the top left corner to create or open a document.'));
    }
    final bool isDesktop = !wxIsWeb() && !wxTheApp.isTouch();
    if (isDesktop) {
      _addText(woTr('Supports the use of AI agents (such as ChatGPT, Claude, Jan AI or Goose AI).'));
    } else {
      _addText(woTr('To use AI agents (such as ChatGPT, Claude, Jan AI or Goose AI) you need to use '
      'the desktop version of WxOffice (also free and open source).'));
    }
    _addText(woTr('This project showcases the capabilities of wxDart as a cross-platform toolkit. '
                  'The online and desktop versions are written from the same source code. '
                  'Work in progress: keep a copy of your data. '
                  'Upcoming features are presentations and peer-to-peer collaboration (using Conflict-free '
                  'Replicated Data Type, CRDT). '
                  'This is free software, feel free to contribute. Robert Roebling'));
    final WxBoxSizer links = WxBoxSizer(wxHORIZONTAL);
    links.add(WxHyperlinkCtrl(this, -1, woTr('WxOffice on GitHub'), _wxOfficeUrl), flag: wxRIGHT, border: 24);
    links.add(WxHyperlinkCtrl(this, -1, woTr('wxDart on GitHub'), _wxDartUrl));
    if (!isDesktop) {
      _sizer.add(WxHyperlinkCtrl(this, -1, woTr('Desktop versions'), _desktopUrl),
          flag: wxLEFT | wxRIGHT | wxTOP, border: _border);
    }
    _sizer.addSizer(links, flag: wxLEFT | wxRIGHT | wxTOP | wxBOTTOM, border: _border);
    setSizer(_sizer);
    bindSizeEvent((WxSizeEvent event) {
      _fitPicture();
      event.skip();
    });
  }

  // Makes the picture as wide as there is room for, at most [_width]: the text is
  // laid out as wide as the widest part of the page, and would be cut off with it.
  void _fitPicture() {
    final int room = getClientSize().width * 100 ~/ fromDIP(100) - 2 * _border;
    final int width = room.clamp(100, _width);
    if (width == _pictureWidth) return;
    _pictureWidth = width;
    _picture.setBitmap(wxWelcomePicture(width));
    _picture.setMinSize(WxSize(fromDIP(width), -1));
    layout();
    fitInside();
  }

  /// The widest the text gets.
  static const int maxWidth = 560;

  final int _width = wxTheApp.isTouch() ? 300 : 500;
  late final WxStaticBitmap _picture;
  late int _pictureWidth = _width;
  final List<(WxStaticText, String)> _texts = <(WxStaticText, String)>[];
  final WxBoxSizer _sizer = WxBoxSizer(wxVERTICAL);

  void _addText(String text, {bool heading = false}) {
    // The heading wraps only on phones: with wxST_WRAP the control is exactly
    // as wide as its text, and Windows then may wrap the last word.
    final bool wrap = !heading || wxTheApp.isTouch();
    final WxStaticText label = WxStaticText(this, -1, text, style: wrap ? wxST_WRAP : 0);
    if (heading) {
      label.setFont(wxInterfaceFont(16, bold: true));
    }
    _texts.add((label, text));
    _sizer.add(label, flag: wxLEFT | wxRIGHT | wxTOP, border: _border);
  }
}

/// Shows the about dialog of the application: in wxDart Native on macOS the
/// one of the system, with the icon and the version of the application.
void woShowAbout(WxWindow parent) => wxAboutBox(
    WxAboutDialogInfo()
      ..setName('WxOffice')
      ..setDescription(woTr('Edits Word documents, images and drawings.\n'
          'Free software under the wxWindows Library Licence, version 3.1.'))
      ..setCopyright('© 2026–2027 Robert Roebling'),
    parent);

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
      label.setFont(wxInterfaceFont(16, bold: true));
    }
    label.wrap(_width);
    _sizer.add(label, flag: wxLEFT | wxRIGHT | wxTOP, border: _border);
  }

  void _addLink(String label, String url) {
    _sizer.add(WxHyperlinkCtrl(this, -1, label, url), flag: wxLEFT | wxRIGHT | wxTOP, border: _border);
  }
}
