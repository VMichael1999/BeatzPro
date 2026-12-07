import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  private var appearanceObservation: NSKeyValueObservation?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()

    updateDockIcon()
    appearanceObservation = NSApp.observe(\.effectiveAppearance) { [weak self] _, _ in
      self?.updateDockIcon()
    }
  }

  /// El icono del Dock sigue el modo claro/oscuro del sistema mientras la app
  /// está abierta. `nil` devuelve el icono claro del paquete.
  private func updateDockIcon() {
    let isDark = NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    NSApp.applicationIconImage = isDark ? NSImage(named: "AppIconDark") : nil
  }
}
