import Foundation
import TDJCore

extension TDJTool {
    static func prepareSharedGridPublication(timing: URL) throws {
        let input = try FileHandle(forReadingFrom: timing)
        defer { try? input.close() }
        let data = try input.read(upToCount: SharedGrid.maximumBytes + 1) ?? Data()
        let grid = try SharedGrid.decode(data)
        let record = GridRecord(recordName: grid.recordName, fields: .init(timing: .init(value: try grid.encoded())))
        try emit(GridRequest(operations: [.init(record: record)]))
    }
}

private struct GridRequest: Encodable {
    let operations: [GridOperation]
}

private struct GridOperation: Encodable {
    let operationType = "create"
    let record: GridRecord
}

private struct GridRecord: Encodable {
    struct Fields: Encodable {
        struct Timing: Encodable {
            let type = "BYTES"
            let value: Data
        }

        let timing: Timing
    }

    let recordName: String
    let recordType = "SharedCorrectedGridV1"
    let fields: Fields
}
