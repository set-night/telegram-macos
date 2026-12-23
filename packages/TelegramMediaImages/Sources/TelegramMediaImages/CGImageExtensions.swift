import Foundation
import FoundationUtils
import LoomCore
import LoomUI
import TelegramUtils

public extension LoomPixelImage {
    func saveToFile(_ path: String) -> Bool {
        guard let data = encodedMediaImage(self, type: "public.png") else { return false }
        return (try? data.write(to: URL(fileURLWithPath: path), options: .atomic)) != nil
    }

    var blurred: LoomPixelImage {
        blurredMediaImage(self, size: size.multipliedByScreenScale().aspectFitted(CGSize(width: 50, height: 50)), strong: true)!
    }
}
