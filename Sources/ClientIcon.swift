import Foundation

/// Reads the original 256px icon from a Windows client's PE resource section.
/// Only the PNG resource is retained. No part of the executable is modified.
enum ClientIcon {
    private struct Entry {
        let id: Int
        let offset: Int
        let isDirectory: Bool
    }

    private struct Section {
        let address: Int
        let size: Int
        let fileOffset: Int
    }

    private struct InvalidResource: Error {}

    private struct Reader {
        let data: Data

        func bytes(_ offset: Int, _ count: Int) throws -> Data {
            guard offset >= 0, count >= 0, offset <= data.count, count <= data.count - offset else {
                throw InvalidResource()
            }
            return data.subdata(in: offset..<(offset + count))
        }

        func number(_ offset: Int, _ count: Int) throws -> Int {
            try bytes(offset, count).enumerated().reduce(0) { value, part in
                value | Int(part.element) << (part.offset * 8)
            }
        }

        func entries(at offset: Int) throws -> [Entry] {
            let count = try number(offset + 12, 2) + number(offset + 14, 2)
            guard count <= 4096 else { throw InvalidResource() }
            return try (0..<count).map { index in
                let entry = offset + 16 + index * 8
                let name = try number(entry, 4)
                let target = try number(entry + 4, 4)
                return Entry(id: name, offset: target & 0x7fff_ffff, isDirectory: target & 0x8000_0000 != 0)
            }
        }
    }

    static func extract(from executable: URL) throws -> Data {
        let pe = Reader(data: try Data(contentsOf: executable, options: [.mappedIfSafe]))
        let header = try pe.number(0x3c, 4)
        let optional = header + 24
        guard try pe.number(0, 2) == 0x5a4d, try pe.number(header, 4) == 0x0000_4550,
              try pe.number(optional, 2) == 0x20b, try pe.number(optional + 108, 4) > 2
        else { throw InvalidResource() }

        let sectionCount = try pe.number(header + 6, 2)
        let optionalSize = try pe.number(header + 20, 2)
        guard sectionCount <= 96, optionalSize >= 136 else { throw InvalidResource() }
        let sections = try (0..<sectionCount).map { index in
            let offset = optional + optionalSize + index * 40
            return try Section(address: pe.number(offset + 12, 4),
                               size: pe.number(offset + 16, 4),
                               fileOffset: pe.number(offset + 20, 4))
        }

        func fileOffset(address: Int, size: Int) throws -> Int {
            guard let section = sections.first(where: {
                address >= $0.address && address - $0.address < $0.size
            }), size <= section.size - (address - section.address) else { throw InvalidResource() }
            return section.fileOffset + address - section.address
        }

        let address = try pe.number(optional + 128, 4)
        let resourceSize = try pe.number(optional + 132, 4)
        guard let section = sections.first(where: {
            address >= $0.address && address - $0.address < $0.size
        }), resourceSize >= 16 else { throw InvalidResource() }
        let base = try fileOffset(address: address, size: 16)
        // Resource data can live in several sections. Bound directory entries
        // by the on-disk section; each image is resolved separately by RVA.
        let directorySize = min(resourceSize, section.size - (address - section.address), 16_777_216)
        let resources = Reader(data: try pe.bytes(base, directorySize))
        let types = try resources.entries(at: 0)
        guard let group = types.first(where: { $0.id == 14 && $0.isDirectory }),
              let icons = types.first(where: { $0.id == 3 && $0.isDirectory }),
              let primary = try resources.entries(at: group.offset).first(where: { $0.isDirectory })
        else { throw InvalidResource() }

        func payload(of entry: Entry) throws -> Data {
            guard let language = try resources.entries(at: entry.offset).first(where: { !$0.isDirectory })
            else { throw InvalidResource() }
            let address = try resources.number(language.offset, 4)
            let size = try resources.number(language.offset + 4, 4)
            guard size <= 4_194_304 else { throw InvalidResource() }
            return try pe.bytes(fileOffset(address: address, size: size), size)
        }

        let groupIcon = try Reader(data: payload(of: primary))
        let imageCount = try groupIcon.number(4, 2)
        guard imageCount <= 256 else { throw InvalidResource() }
        let images = try resources.entries(at: icons.offset)
        for index in 0..<imageCount {
            let offset = 6 + 14 * index
            // A zero width or height in GRPICONDIRENTRY denotes 256 pixels.
            guard try groupIcon.number(offset, 2) == 0 else { continue }
            let id = try groupIcon.number(offset + 12, 2)
            guard let entry = images.first(where: { $0.id == id && $0.isDirectory }) else { continue }
            let png = try payload(of: entry)
            guard png.starts(with: [0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]) else { continue }
            return record("icns", payload: record("ic08", payload: png))
        }
        throw InvalidResource()
    }

    private static func record(_ type: String, payload: Data) -> Data {
        var data = Data(type.utf8)
        var length = UInt32(payload.count + 8).bigEndian
        withUnsafeBytes(of: &length) { data.append(contentsOf: $0) }
        data.append(payload)
        return data
    }
}
