import Cocoa
import FlutterMacOS

class MainFlutterWindow: NSWindow {
  private var tapFlowPlugin: TapFlowPlugin?

  override func awakeFromNib() {
    let flutterViewController = FlutterViewController()
    let windowFrame = self.frame
    self.contentViewController = flutterViewController
    self.setFrame(windowFrame, display: true)

    RegisterGeneratedPlugins(registry: flutterViewController)
    tapFlowPlugin = TapFlowPlugin(messenger: flutterViewController.engine.binaryMessenger)

    super.awakeFromNib()
  }
}
