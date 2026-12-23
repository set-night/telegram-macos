import Foundation; import LoomCore
import FoundationUtils
import PlatformServices
import TelegramUtils
import ImageDecodeXPC
import SwiftSignalKit

public func isolatedImageSignal(_ url: URL) -> Signal<LoomPixelImage?, NoError> {
    return Signal { subscriber in
        isolatedImage(contentsOf: url) { image in
            subscriber.putNext(image)
            subscriber.putCompletion()
        }
        return EmptyDisposable
    }
}

func isolatedImageSignal(_ data: Data) -> Signal<LoomPixelImage?, NoError> {
    return Signal { subscriber in
        isolatedImage(data: data) { image in
            subscriber.putNext(image)
            subscriber.putCompletion()
        }
        return EmptyDisposable
    }
}

func writeTemporaryImage(_ data: Data, fileExtension: String, directory: URL = FileManager.default.temporaryDirectory) -> URL? {
    let file = directory.appendingPathComponent("tg_image_\(UInt32.random(in: .min ... .max)).\(fileExtension)")
    guard !data.isEmpty, (try? data.write(to: file, options: .atomic)) != nil else { return nil }
    return file
}

func temporaryImageSignal(_ prepare: @escaping () -> (data: Data, fileExtension: String)?) -> Signal<String, NoError> {
    return Signal { subscriber in
        if let output = prepare(), let file = writeTemporaryImage(output.data, fileExtension: output.fileExtension) {
            subscriber.putNext(file.path)
        }
        subscriber.putCompletion()
        return EmptyDisposable
    } |> runOn(resourcesQueue)
}

public func putToTemp(imageData: Data, compress: Bool = true, typeIdentifier: String? = nil) -> Signal<String, NoError> {
    if isPDFImport(imageData) {
        return isolatedImageSignal(imageData) |> mapToSignal { image in
            guard let image else { return .complete() }
            return putToTemp(image: image, compress: compress, typeIdentifier: typeIdentifier)
        }
    }
    return temporaryImageSignal {
        let isTIFF = imageData.starts(with: [0x49, 0x49, 0x2a, 0x00]) || imageData.starts(with: [0x4d, 0x4d, 0x00, 0x2a])
        switch isolatedImportFile(data: imageData, compress: compress, fallbackTypeIdentifier: typeIdentifier ?? (isTIFF ? "public.tiff" : nil)) {
        case let .original(type):
            return (imageData, temporaryImageExtension(type))
        case let .decoded(image, type):
            if compress {
                return compressImageToJPEG(image, quality: 0.83).map { ($0, temporaryImageExtension("public.jpeg")) }
            }
            let outputType = typeIdentifier ?? type
            return Platform.current.imageData(image, type: outputType, quality: nil, maxPixelSize: nil).map { ($0, temporaryImageExtension(outputType)) }
        case .none:
            return nil
        }
    }
}
