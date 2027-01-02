import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  // wxDart Native draws its own windows with wxWidgets; the Flutter window
  // only hosts the Dart code and must stay hidden. wxDart Flutter draws into
  // this window. The port is recognised by the bridge library in the bundle
  // (remove it, e.g. with `flutter clean`, when switching back to Flutter).
  static let usesWxDartNative: Bool = FileManager.default.fileExists(
    atPath: (Bundle.main.privateFrameworksPath ?? "") + "/libwxdart.dylib")

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)
    if MainFlutterWindow.usesWxDartNative {
      MainFlutterWindow.undoInTextFields()
    }

    super.awakeFromNib()
  }

  // Cmd+Z and Shift+Cmd+Z in a native text field. The menu bar of wxDart
  // Native (mac_menu_bar.dart of wo_shell) replaces the one of MainMenu.xib,
  // whose Undo did this; wxWidgets has no undo for fields of one line.
  private static func undoInTextFields() {
    _ = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
      let modifiers = event.modifierFlags.intersection([.command, .shift, .option, .control])
      guard modifiers == [.command] || modifiers == [.command, .shift],
        event.charactersIgnoringModifiers?.lowercased() == "z",
        let text = NSApp.keyWindow?.firstResponder as? NSTextView,
        let manager = text.undoManager
      else { return event }
      if modifiers.contains(.shift) {
        if manager.canRedo { manager.redo() }
      } else if manager.canUndo {
        manager.undo()
      }
      return nil
    }
  }

  override public func order(_ place: NSWindow.OrderingMode, relativeTo otherWin: Int) {
    super.order(place, relativeTo: otherWin)
    if MainFlutterWindow.usesWxDartNative {
      self.setIsVisible(false)
    }
  }
}
