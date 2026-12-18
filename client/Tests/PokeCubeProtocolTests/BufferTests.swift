import XCTest
@testable import PokeCubeProtocol

final class BufferTests: XCTestCase {
    func testVarIntBoundaries() throws {
        var known = try WireWriter()
        try known.varInt(300)
        XCTAssertEqual(known.bytes, [0xAC, 0x02])
        for value in [Int32.min, -1, 0, 1, 127, 128, 16383, 16384, Int32.max] {
            var writer = try WireWriter()
            try writer.varInt(value)
            var reader = try WireReader(writer.bytes)
            XCTAssertEqual(try reader.varInt(), value)
            try reader.finish()
        }
    }
    func testVarLongBoundaries() throws {
        var overflow = try WireReader([UInt8](repeating: 255, count: 9) + [2])
        XCTAssertThrowsError(try overflow.varLong())
        for value in [Int64.min, -1, 0, 127, 128, Int64.max] {
            var writer = try WireWriter()
            try writer.varLong(value)
            var reader = try WireReader(writer.bytes)
            XCTAssertEqual(try reader.varLong(), value)
            try reader.finish()
        }
    }
    func testMalformedAndTruncated() throws {
        let fixtures: [[UInt8]] = [[], [128], [255,255,255,255,16], [128,128,128,128,128]]
        for bytes in fixtures {
            var reader = try WireReader(bytes)
            XCTAssertThrowsError(try reader.varInt())
        }
        var reader = try WireReader([0])
        XCTAssertThrowsError(try reader.fixed(Int64.self))
        XCTAssertThrowsError(try WireReader([0,1], limit: 1))
        var writer = try WireWriter(limit: 1)
        XCTAssertThrowsError(try writer.fixed(UInt16(1)))
        XCTAssertEqual(writer.bytes, [])
    }
    func testStringsAndUUID() throws {
        var writer = try WireWriter()
        let id = UUID(uuid: (0,1,2,3,4,5,6,7,8,9,10,11,12,13,14,15))
        try writer.string("a\u{1F600}", maxUnits: 3)
        try writer.uuid(id)
        try writer.fixed(Int32.min)
        var reader = try WireReader(writer.bytes)
        XCTAssertEqual(try reader.string(maxUnits: 3), "a\u{1F600}")
        XCTAssertEqual(try reader.uuid(), id)
        XCTAssertEqual(try reader.fixed(Int32.self), .min)
        try reader.finish()
        XCTAssertThrowsError(try writer.string("\u{1F600}", maxUnits: 1))
        var invalid = try WireReader([1,255])
        XCTAssertThrowsError(try invalid.string())
        var oversized = try WireReader([4,65,65,65,65])
        XCTAssertThrowsError(try oversized.string(maxUnits: 1))
    }
}
