import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  private var appearanceObservation: NSKeyValueObservation?
  private var flutterViewController: FlutterViewController?
  private var lifecycleObservers: [NSObjectProtocol] = []

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    self.flutterViewController = flutterViewController
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)

    super.awakeFromNib()

    keepFlutterResumedWhenVisible()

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

  /// Workaround del bug flutter/flutter#155977 (corregido en el motor en
  /// agosto de 2026, posterior a Flutter 3.41.9): macOS no siempre avisa de que
  /// la ventana vuelve a ser visible, el motor se queda en `hidden` y no pide
  /// fotogramas hasta redimensionar la ventana. Al volver a estar activa o
  /// visible se le avisa a Flutter de que la app está `resumed`.
  private func keepFlutterResumedWhenVisible() {
    let center = NotificationCenter.default
    let resume: (Notification) -> Void = { [weak self] _ in
      guard let self = self, self.occlusionState.contains(.visible) || NSApp.isActive else { return }
      // Después de que el motor procese su propia notificación.
      DispatchQueue.main.async { [weak self] in
        guard let engine = self?.flutterViewController?.engine else { return }
        engine.binaryMessenger.send(
          onChannel: "flutter/lifecycle",
          message: "AppLifecycleState.resumed".data(using: .utf8))
      }
    }
    lifecycleObservers = [
      center.addObserver(forName: NSApplication.didBecomeActiveNotification, object: nil, queue: .main, using: resume),
      center.addObserver(forName: NSWindow.didChangeOcclusionStateNotification, object: self, queue: .main, using: resume),
      center.addObserver(forName: NSWindow.didDeminiaturizeNotification, object: self, queue: .main, using: resume),
    ]
  }
}
