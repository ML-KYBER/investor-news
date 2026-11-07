import SwiftUI

final class AppDelegate: NSObject, UIApplicationDelegate {
    func application(_ application: UIApplication, supportedInterfaceOrientationsFor window: UIWindow?) -> UIInterfaceOrientationMask {
        Rotation.mask
    }
}

enum Rotation {
    private static var holders = 0

    static var mask: UIInterfaceOrientationMask {
        if UIDevice.current.userInterfaceIdiom == .pad {
            return .all
        }
        return holders > 0 ? .allButUpsideDown : .portrait
    }

    static func hold() {
        holders += 1
        update(nil)
    }

    static func release() {
        holders = max(0, holders - 1)
        update(holders == 0 ? .portrait : nil)
    }

    static func turn(to orientations: UIInterfaceOrientationMask) {
        update(orientations)
    }

    private static func update(_ preferred: UIInterfaceOrientationMask?) {
        for scene in UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }) {
            var controller = scene.keyWindow?.rootViewController
            while let current = controller {
                current.setNeedsUpdateOfSupportedInterfaceOrientations()
                controller = current.presentedViewController
            }
            if let preferred, UIDevice.current.userInterfaceIdiom != .pad {
                scene.requestGeometryUpdate(.iOS(interfaceOrientations: preferred), errorHandler: nil)
            }
        }
    }
}

extension View {
    func rotates() -> some View {
        onAppear {
            Rotation.hold()
        }
        .onDisappear {
            Rotation.release()
        }
    }
}
