// The welcome dialog shown at the start, and the dialog with the licence and
// the contributors. To be moved to wo_shell, as text directly on the start
// screen.

import 'package:wo_core/wo_core.dart';
import 'package:wx_dart/wx_dart.dart';

const String _wxOfficeUrl = 'https://github.com/RobertRoeb/wx_office';
const String _wxDartUrl = 'https://github.com/RobertRoeb/wx_dart';

/// Shows the welcome dialog over [parent]; [onClosed] is called after it.
void woShowWelcome(WxWindow parent, void Function() onClosed) =>
    _WxWelcomeDialog(parent).showModal((int ret, Object? _) => onClosed());

/// Shows the licence and the contributors over [parent].
void woShowLicence(WxWindow parent) => _WxLicenceDialog(parent).showModal((int ret, Object? _) {});

// A dialog with a heading, paragraphs and links.
class _WxTextDialog extends WxDialog {
  _WxTextDialog(WxWindow parent, String title) : super(parent, -1, title);

  static const int _textWidth = 440;

  final WxBoxSizer _sizer = WxBoxSizer(wxVERTICAL);

  // (a phone is narrower than the text of the desktop)
  int get _width => wxTheApp.isTouch() ? 300 : _textWidth;

  void _addText(String text, {bool heading = false}) {
    final WxStaticText label = WxStaticText(this, -1, text);
    if (heading) {
      label.setFont(WxFont(16, weight: wxFONTWEIGHT_BOLD));
    }
    label.wrap(_width);
    _sizer.add(label, flag: wxLEFT | wxRIGHT | wxTOP, border: 16);
  }

  void _addLink(String label, String url) {
    _sizer.add(WxHyperlinkCtrl(this, -1, label, url), flag: wxLEFT | wxRIGHT | wxTOP, border: 16);
  }

  void _finish() {
    _sizer.addSizer(createStdDialogButtonSizer(wxOK), flag: wxEXPAND | wxALL, border: 16);
    setSizerAndFit(_sizer);
    centreOnParent();
  }
}

class _WxWelcomeDialog extends _WxTextDialog {
  _WxWelcomeDialog(WxWindow parent) : super(parent, woTr('Welcome')) {
    _addText(woTr('Welcome to WxOffice Writer'), heading: true);
    _addText(woTr('This is a proof of concept: keep a copy of your data.'));
    _addText(woTr('The goal is a fully functional word processor that runs in a browser and natively on the desktop, '
        'and that works on DOCX files without loss of data.'));
    _addText(woTr('Main features implemented: new, open and save, text formatting, paragraph formatting, lists, '
        'copy and paste, drag and drop.'));
    _addText(woTr('This is free software, feel free to contribute. Have a look at the projects:'));
    _addLink(woTr('WxOffice on GitHub'), _wxOfficeUrl);
    _addLink(woTr('wxDart on GitHub'), _wxDartUrl);
    const int id = 5920;
    _sizer.add(WxButton(this, id, woTr('Licence and contributors')), flag: wxLEFT | wxRIGHT | wxTOP, border: 16);
    bindButtonEvent((_) => woShowLicence(this), id);
    _finish();
  }
}

class _WxLicenceDialog extends _WxTextDialog {
  _WxLicenceDialog(WxWindow parent) : super(parent, woTr('Licence and contributors')) {
    _addText(woTr('Licence'), heading: true);
    _addText(woTr('WxOffice and wxDart are free software under the wxWindows Library Licence, version 3.1.'));
    _addLink(woTr('Text of the licence'), '$_wxOfficeUrl/blob/main/LICENSE');
    _addText(woTr('Contributors'), heading: true);
    _addText('Robert Roebling');
    _addLink(woTr('All contributors on GitHub'), '$_wxOfficeUrl/graphs/contributors');
    _finish();
  }
}
