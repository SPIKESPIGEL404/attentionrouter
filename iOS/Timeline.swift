import SwiftUI
import PhotosUI

struct SamplePage: View {
    let title: String
    let subtitle: String
    let symbol: String
    let color: Color

    static let pages = [
        SamplePage(title: "Learn Swift", subtitle: "Lesson 4 · Actors and shared state", symbol: "swift", color: .orange),
        SamplePage(title: "Street food", subtitle: "Trending videos · A tour of Taipei", symbol: "fork.knife", color: .pink),
        SamplePage(title: "Puppy videos", subtitle: "Recommended clips · 2.4M views", symbol: "pawprint.fill", color: .indigo),
        SamplePage(title: "Game highlights", subtitle: "Trending videos · Basketball playoffs", symbol: "basketball.fill", color: .blue)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            Label("Discover", systemImage: "safari.fill").font(.headline)
            Image(systemName: symbol)
                .font(.system(size: 78, weight: .medium))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(color.gradient, in: .rect(cornerRadius: 20))
            Text(title).font(.title.bold())
            Text(subtitle).font(.body)
        }
        .padding(24)
        .frame(width: 375, height: 560)
        .foregroundStyle(.black)
        .background(.white)
        .environment(\.colorScheme, .light)
    }

    static func images() throws -> [Data] {
        try pages.map { page in
            let renderer = ImageRenderer(content: page)
            renderer.scale = 2
            guard let data = renderer.uiImage?.jpegData(compressionQuality: 0.85) else { throw VisionError.invalidFrames }
            return data
        }
    }
}

enum Timeline {
    static func load(_ items: [PhotosPickerItem]) async throws -> [Data] {
        var photos: [Data] = []
        for item in items {
            try Task.checkCancellation()
            guard let bytes = try await item.loadTransferable(type: Data.self),
                  let source = CGImageSourceCreateWithData(bytes as CFData, nil),
                  let thumb = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                    kCGImageSourceCreateThumbnailFromImageAlways: true,
                    kCGImageSourceCreateThumbnailWithTransform: true,
                    kCGImageSourceThumbnailMaxPixelSize: 1600
                  ] as CFDictionary),
                  let jpeg = UIImage(cgImage: thumb).jpegData(compressionQuality: 0.82) else {
                throw VisionError.invalidFrames
            }
            photos.append(jpeg)
        }
        return photos
    }

    // Replay offsets are simulated; original EXIF metadata never leaves the import step.
    static let offsets: [TimeInterval] = [-60, -30, -10, 0]
}
