import Darwin
import FanHardware
import Foundation

actor ControlSession {
  enum Failure: LocalizedError {
    case missingHelper, socket, authorization, disconnected

    var errorDescription: String? {
      switch self {
      case .missingHelper: "Open the packaged AirShift.app to enable fan control.".localized
      case .socket: "Could not open a private channel for fan control.".localized
      case .authorization:
        "Administrator approval was canceled or the helper could not start.".localized
      case .disconnected:
        "The fan control helper disconnected. Automatic control was requested.".localized
      }
    }
  }

  private var socket: Int32 = -1

  func open() throws {
    guard socket < 0 else { return }
    let helper = Bundle.main.bundleURL.appending(path: "Contents/Helpers/AirShiftHelper").path
    guard FileManager.default.isExecutableFile(atPath: helper) else { throw Failure.missingHelper }

    var directory = Array("/tmp/airshift.XXXXXXXX".utf8CString)
    guard
      let privateDirectory = directory.withUnsafeMutableBufferPointer({ bytes in
        mkdtemp(bytes.baseAddress).map { String(cString: $0) }
      })
    else { throw Failure.socket }
    defer { try? FileManager.default.removeItem(atPath: privateDirectory) }
    let path = privateDirectory + "/control"
    let listener = fan_listen(path)
    guard listener >= 0 else { throw Failure.socket }
    defer { close(listener) }

    let authorization = Process()
    authorization.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
    authorization.arguments = [
      "-e",
      """
      on run argv
        do shell script ((quoted form of item 1 of argv) & " " & (quoted form of item 2 of argv) & " " & (quoted form of item 3 of argv)) with prompt (item 4 of argv) with administrator privileges
      end run
      """,
      helper, path, String(getuid()),
      "AirShift needs administrator approval to control your Mac's fans until you pause control or quit."
        .localized,
    ]
    authorization.standardOutput = FileHandle.nullDevice
    authorization.standardError = FileHandle.nullDevice
    try authorization.run()

    var readable = pollfd(fd: listener, events: Int16(POLLIN), revents: 0)
    let deadline = ContinuousClock.now + .seconds(120)
    while authorization.isRunning && .now < deadline && !Task.isCancelled {
      if poll(&readable, 1, 250) > 0 {
        let peer = fan_accept_root(listener)
        if peer >= 0 {
          socket = peer
          return
        }
      }
    }
    if authorization.isRunning { authorization.terminate() }
    throw Failure.authorization
  }

  func send(_ requests: [FanRequest]) throws -> [Int32] {
    var frame = FanFrame()
    withUnsafeMutableBytes(of: &frame.fans) { bytes in
      let fans = bytes.bindMemory(to: FanRequest.self)
      for (index, request) in requests.prefix(fans.count).enumerated() {
        fans[index] = request
      }
    }
    var reply = FanReply()
    guard socket >= 0,
      fan_write_exact(socket, &frame, MemoryLayout<FanFrame>.size) != 0,
      fan_read_exact(socket, &reply, MemoryLayout<FanReply>.size, 18_000) != 0
    else {
      stop()
      throw Failure.disconnected
    }
    return withUnsafeBytes(of: reply.results) { Array($0.bindMemory(to: Int32.self)) }
  }

  func stop() {
    if socket >= 0 {
      close(socket)
      socket = -1
    }
  }
}
