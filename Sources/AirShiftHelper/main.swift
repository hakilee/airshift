import Darwin
import FanHardware
import Foundation

guard CommandLine.arguments.count == 3,
      geteuid() == 0,
      let owner = uid_t(CommandLine.arguments[2]), owner != 0
else { exit(64) }

let socket = fan_connect_owner(CommandLine.arguments[1], owner)
guard socket >= 0 else { exit(69) }
defer { close(socket) }

let smc = fan_open()
guard smc != 0 else { exit(69) }
defer { fan_close(smc) }

let count = fan_count(smc)
guard count > 0 else { exit(69) }

var ownership = Array(repeating: FanOwnership(), count: Int(count))
var frame = FanFrame()
var rejectedModes = Array<Int32?>(repeating: nil, count: Int(count))
var restoring = Array(repeating: false, count: Int(count))

while fan_read_exact(socket, &frame, MemoryLayout<FanFrame>.size, 10_000) != 0 {
    var reply = FanReply()
    let thermal = ProcessInfo.processInfo.thermalState
    let hot = thermal != .nominal && thermal != .fair

    withUnsafeBytes(of: frame.fans) { storage in
        let fans = storage.bindMemory(to: FanRequest.self)
        withUnsafeMutableBytes(of: &reply.results) { storage in
            let results = storage.bindMemory(to: Int32.self)
            let valid = fans.allSatisfy { (0...2).contains($0.mode) }
            for index in ownership.indices {
                let request = fans[index]
                let reset = !valid || (hot && request.mode != FAN_MINIMUM.rawValue)
                if reset || rejectedModes[index] != request.mode {
                    rejectedModes[index] = nil
                }
                let result: FanResult
                if restoring[index] {
                    let restore = fan_apply(smc, Int32(index), FanRequest(), &ownership[index])
                    restoring[index] = restore != FAN_OK
                    result = restore == FAN_OK && rejectedModes[index] != nil ? FAN_REJECTED : restore
                } else if rejectedModes[index] != nil {
                    result = FAN_REJECTED
                } else {
                    result = fan_apply(
                        smc, Int32(index), reset ? FanRequest() : request, &ownership[index])
                    restoring[index] = result == FAN_RESTORE_FAILED
                    if result == FAN_REJECTED || (restoring[index] && !reset) {
                        rejectedModes[index] = request.mode
                    }
                }
                results[index] = Int32(
                    hot && request.mode == FAN_FIXED.rawValue && result == FAN_OK
                        ? FAN_THERMAL_LIMIT.rawValue : result.rawValue)
            }
        }
    }
    if fan_write_exact(socket, &reply, MemoryLayout<FanReply>.size) == 0 { break }
}

// Restore only fans this session actually took over; retry transient SMC failures.
for _ in 0..<3 {
    for index in ownership.indices where ownership[index].mode != 0 {
        _ = fan_apply(smc, Int32(index), FanRequest(), &ownership[index])
    }
    if ownership.allSatisfy({ $0.mode == 0 }) { break }
    usleep(200_000)
}
if ownership.contains(where: { $0.mode != 0 }) {
    FileHandle.standardError.write(Data("AirShift could not restore automatic fan control.\n".utf8))
    exit(74)
}
