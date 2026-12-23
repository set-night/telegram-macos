import Foundation

struct LoomPreviewSheetLayout {
    let width: Int
    let height: Int
    private let images: [CGSize]
    private let columns: Int
    private let cell: (width: Int, height: Int)

    init(images: [CGSize]) {
        self.images = images
        columns = images.count == 4 ? 2 : max(1, min(3, images.count))
        let rows = (images.count + columns - 1) / columns
        cell = (max(290, min(520, Int(images.map(\.width).max() ?? 0))), min(760, Int(images.map(\.height).max() ?? 0)))
        width = columns * (cell.width + 16) + 16
        height = rows * (cell.height + 50) + 12
    }

    private func origin(_ index: Int) -> (x: Int, top: Int) {
        (16 + index % columns * (cell.width + 16), height - index / columns * (cell.height + 50))
    }

    func label(_ index: Int) -> CGRect {
        let (x, top) = origin(index)
        return CGRect(x: x, y: top - 31, width: cell.width, height: 18)
    }

    func image(_ index: Int) -> CGRect {
        let (x, top) = origin(index), image = images[index]
        let scale = min(CGFloat(cell.width) / image.width, CGFloat(cell.height) / image.height, 1)
        let size = CGSize(width: image.width * scale, height: image.height * scale)
        return CGRect(x: CGFloat(x) + (CGFloat(cell.width) - size.width) / 2, y: CGFloat(top - 40) - size.height, width: size.width, height: size.height)
    }
}
