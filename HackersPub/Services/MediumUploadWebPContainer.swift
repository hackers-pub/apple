import Foundation

/// Rewrites an animated WebP file with only the parts that draw it.
///
/// ImageIO reads WebP but cannot write it, and converting an animation to GIF or PNG would cost
/// colours or the server's animation support. Copying a short list of known chunks keeps every
/// frame bit for bit and leaves out EXIF, XMP and anything unknown.
enum MediumUploadWebPContainer {
    private struct Chunk {
        let type: String
        let payload: Data
    }

    private static let headerLength = 12
    private static let chunkHeaderLength = 8
    private static let frameHeaderLength = 16
    private static let extendedHeaderLength = 10
    private static let fileChunkTypes: Set<String> = ["VP8X", "ICCP", "ANIM", "ANMF"]
    private static let frameChunkTypes: Set<String> = ["ALPH", "VP8 ", "VP8L"]
    /// The EXIF (0x08) and XMP (0x04) bits of the VP8X flags.
    private static let metadataFlags: UInt8 = 0x0C

    /// Returns `nil` when `data` is not a well-formed animated WebP file.
    static func removingMetadata(from data: Data) -> Data? {
        let data = Data(data)
        guard data.count >= headerLength,
              text(in: data, at: 0) == "RIFF",
              text(in: data, at: 8) == "WEBP",
              let riffLength = length(in: data, at: 4),
              riffLength >= 4,
              riffLength <= data.count - chunkHeaderLength,
              let chunks = chunks(in: data.subdata(in: headerLength ..< chunkHeaderLength + riffLength)),
              chunks.first?.type == "VP8X",
              chunks.contains(where: { $0.type == "ANMF" })
        else {
            return nil
        }

        var body = Data("WEBP".utf8)
        for chunk in chunks where fileChunkTypes.contains(chunk.type) {
            var payload = chunk.payload
            switch chunk.type {
            case "VP8X":
                guard payload.count == extendedHeaderLength else { return nil }
                payload[0] &= ~metadataFlags
            case "ANMF":
                guard let frame = frameRemovingUnknownChunks(payload) else { return nil }
                payload = frame
            default:
                break
            }
            append(Chunk(type: chunk.type, payload: payload), to: &body)
        }

        var result = Data("RIFF".utf8)
        appendLength(body.count, to: &result)
        result.append(body)
        return result
    }

    private static func frameRemovingUnknownChunks(_ frame: Data) -> Data? {
        guard frame.count > frameHeaderLength,
              let chunks = chunks(in: frame.subdata(in: frameHeaderLength ..< frame.count))
        else {
            return nil
        }
        var result = frame.subdata(in: 0 ..< frameHeaderLength)
        for chunk in chunks where frameChunkTypes.contains(chunk.type) {
            append(chunk, to: &result)
        }
        return result
    }

    private static func chunks(in data: Data) -> [Chunk]? {
        var chunks: [Chunk] = []
        var offset = 0
        while offset < data.count {
            guard let type = text(in: data, at: offset),
                  let length = length(in: data, at: offset + 4),
                  length <= data.count - offset - chunkHeaderLength
            else {
                return nil
            }
            let start = offset + chunkHeaderLength
            chunks.append(Chunk(type: type, payload: data.subdata(in: start ..< start + length)))
            offset = start + length + length % 2
        }
        return chunks
    }

    private static func append(_ chunk: Chunk, to data: inout Data) {
        data.append(Data(chunk.type.utf8))
        appendLength(chunk.payload.count, to: &data)
        data.append(chunk.payload)
        if !chunk.payload.count.isMultiple(of: 2) {
            data.append(0)
        }
    }

    private static func appendLength(_ length: Int, to data: inout Data) {
        let value = UInt32(length)
        data.append(contentsOf: (0 ..< 4).map { UInt8(truncatingIfNeeded: value >> ($0 * 8)) })
    }

    private static func text(in data: Data, at offset: Int) -> String? {
        guard offset + 4 <= data.count else { return nil }
        return String(bytes: data[offset ..< offset + 4], encoding: .ascii)
    }

    private static func length(in data: Data, at offset: Int) -> Int? {
        guard offset + 4 <= data.count else { return nil }
        return (0 ..< 4).reduce(0) { $0 | Int(data[offset + $1]) << ($1 * 8) }
    }
}
