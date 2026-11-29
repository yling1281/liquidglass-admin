import Foundation
import Compression

// 极简 ZIP 读取器。EPUB 就是个 zip，而 iOS 没有现成的解压 API，
// 所以这里自己读中央目录 + 用 Compression 框架做 raw DEFLATE 解压。
struct ZipEntry {
    let name: String
    let method: UInt16
    let compressedSize: Int
    let uncompressedSize: Int
    let localOffset: Int
}

enum ZipFailure: Error {
    case badArchive
}

struct ZipArchive {
    private let bytes: [UInt8]
    private let map: [String: ZipEntry]

    init(data: Data) throws {
        let b = [UInt8](data)
        guard let eocd = ZipArchive.findEOCD(b) else { throw ZipFailure.badArchive }
        let count = Int(ZipArchive.u16(b, eocd + 10))
        var off = Int(ZipArchive.u32(b, eocd + 16))
        var table: [String: ZipEntry] = [:]

        var i = 0
        while i < count {
            guard off + 46 <= b.count, ZipArchive.u32(b, off) == 0x0201_4B50 else { break }
            let method = ZipArchive.u16(b, off + 10)
            let comp = Int(ZipArchive.u32(b, off + 20))
            let uncomp = Int(ZipArchive.u32(b, off + 24))
            let nameLen = Int(ZipArchive.u16(b, off + 28))
            let extraLen = Int(ZipArchive.u16(b, off + 30))
            let commentLen = Int(ZipArchive.u16(b, off + 32))
            let local = Int(ZipArchive.u32(b, off + 42))
            guard off + 46 + nameLen <= b.count else { break }

            let nameBytes = Array(b[(off + 46)..<(off + 46 + nameLen)])
            let name = String(decoding: nameBytes, as: UTF8.self)
            table[name] = ZipEntry(
                name: name,
                method: method,
                compressedSize: comp,
                uncompressedSize: uncomp,
                localOffset: local
            )
            off += 46 + nameLen + extraLen + commentLen
            i += 1
        }

        bytes = b
        map = table
    }

    var names: [String] { Array(map.keys) }

    func data(_ name: String) -> Data? {
        guard let e = map[name] else { return nil }
        return read(e)
    }

    func text(_ name: String) -> String? {
        guard let d = data(name) else { return nil }
        return TextDecode.string(from: d)
    }

    private func read(_ e: ZipEntry) -> Data? {
        let lo = e.localOffset
        guard lo + 30 <= bytes.count, ZipArchive.u32(bytes, lo) == 0x0403_4B50 else { return nil }
        let nameLen = Int(ZipArchive.u16(bytes, lo + 26))
        let extraLen = Int(ZipArchive.u16(bytes, lo + 28))
        let start = lo + 30 + nameLen + extraLen
        guard start + e.compressedSize <= bytes.count else { return nil }
        let payload = Array(bytes[start..<(start + e.compressedSize)])
        if e.method == 0 { return Data(payload) }
        guard let out = ZipArchive.inflate(payload, size: e.uncompressedSize) else { return nil }
        return Data(out)
    }

    private static func inflate(_ src: [UInt8], size: Int) -> [UInt8]? {
        guard size > 0, !src.isEmpty else { return nil }
        let dst = UnsafeMutablePointer<UInt8>.allocate(capacity: size)
        defer { dst.deallocate() }
        let n = src.withUnsafeBufferPointer { s -> Int in
            guard let base = s.baseAddress else { return 0 }
            return compression_decode_buffer(dst, size, base, s.count, nil, COMPRESSION_ZLIB)
        }
        guard n > 0 else { return nil }
        return Array(UnsafeBufferPointer(start: dst, count: n))
    }

    private static func findEOCD(_ b: [UInt8]) -> Int? {
        guard b.count >= 22 else { return nil }
        let lower = max(0, b.count - 22 - 65535)
        var i = b.count - 22
        while i >= lower {
            if b[i] == 0x50, b[i + 1] == 0x4B, b[i + 2] == 0x05, b[i + 3] == 0x06 { return i }
            i -= 1
        }
        return nil
    }

    private static func u16(_ b: [UInt8], _ i: Int) -> UInt16 {
        guard i + 1 < b.count else { return 0 }
        return UInt16(b[i]) | (UInt16(b[i + 1]) << 8)
    }

    private static func u32(_ b: [UInt8], _ i: Int) -> UInt32 {
        guard i + 3 < b.count else { return 0 }
        return UInt32(b[i]) | (UInt32(b[i + 1]) << 8) | (UInt32(b[i + 2]) << 16) | (UInt32(b[i + 3]) << 24)
    }
}
