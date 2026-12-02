import AVFoundation
import Foundation

enum Probe {
  static let yeetId = "5c3ed8a6-ef04-4dcf-9dc6-f01e44df4239"
  static let base = "https://crazy-sounds-api.djkoketico.workers.dev/v1/sounds/\(yeetId)"

  static func runAll() async -> String {
    do {
      let session = AVAudioSession.sharedInstance()
      try session.setCategory(.playback, mode: .default, options: [])
      try session.setActive(true)
      NSLog("CS-AUDIO session category=playback active=true")
    } catch {
      NSLog("CS-AUDIO session error=%@", error.localizedDescription)
    }

    var lines: [String] = []
    guard let remoteBare = URL(string: "\(base)/audio"),
          let remoteM4a = URL(string: "\(base)/audio.m4a") else {
      return "CS-AUDIO-DONE failed to build URLs"
    }

    lines.append(await runCase(name: "remote-/audio", url: remoteBare))
    lines.append(await runCase(name: "remote-/audio.m4a", url: remoteM4a))

    do {
      let tmp = FileManager.default.temporaryDirectory.appendingPathComponent("\(yeetId).m4a")
      let (data, resp) = try await URLSession.shared.data(from: remoteM4a)
      let http = resp as? HTTPURLResponse
      let type = http?.value(forHTTPHeaderField: "Content-Type") ?? "none"
      let status = http?.statusCode ?? -1
      NSLog("CS-AUDIO download status=%d contentType=%@ bytes=%d path=%@", status, type, data.count, tmp.path)
      if status != 200 || data.count < 64 {
        lines.append("CS-AUDIO case=local-file.m4a readyToPlay=false playing=false error=download HTTP \(status) \(type) bytes=\(data.count)")
      } else {
        if FileManager.default.fileExists(atPath: tmp.path) {
          try FileManager.default.removeItem(at: tmp)
        }
        try data.write(to: tmp)
        lines.append(await runCase(name: "local-file.m4a", url: tmp))
      }
    } catch {
      NSLog("CS-AUDIO download error=%@", error.localizedDescription)
      lines.append("CS-AUDIO case=local-file.m4a readyToPlay=false playing=false error=download \(error.localizedDescription)")
    }

    let report = lines.joined(separator: "\n")
    NSLog("CS-AUDIO-DONE\n%@", report)
    return report
  }

  private static func runCase(name: String, url: URL) async -> String {
    let item = AVPlayerItem(url: url)
    let player = AVPlayer(playerItem: item)
    let loaded = await wait(seconds: 15) {
      item.status == .readyToPlay || item.status == .failed
    }
    let ready = item.status == .readyToPlay
    var err = item.error?.localizedDescription
    if !loaded && !ready { err = err ?? "timeout waiting for readyToPlay" }
    NSLog(
      "CS-AUDIO case=%@ url=%@ readyToPlay=%@ status=%d error=%@",
      name,
      url.absoluteString,
      ready ? "true" : "false",
      item.status.rawValue,
      err ?? "none"
    )

    var playing = false
    var rate: Float = 0
    var tcs = -1
    var time: Double = 0
    if ready {
      player.playImmediately(atRate: 1)
      playing = await wait(seconds: 8) {
        player.timeControlStatus == .playing || player.rate > 0 || (player.currentTime().seconds.isFinite && player.currentTime().seconds > 0)
      }
      rate = player.rate
      tcs = player.timeControlStatus.rawValue
      time = player.currentTime().seconds
      if item.status == .failed {
        err = item.error?.localizedDescription ?? err
        playing = false
      }
    }
    NSLog(
      "CS-AUDIO case=%@ playing=%@ rate=%f timeControl=%d currentTime=%f error=%@",
      name,
      playing ? "true" : "false",
      rate,
      tcs,
      time,
      err ?? "none"
    )
    player.pause()
    player.replaceCurrentItem(with: nil)
    return "CS-AUDIO case=\(name) readyToPlay=\(ready) playing=\(playing) currentTime=\(String(format: "%.3f", time)) error=\(err ?? "none")"
  }

  private static func wait(seconds: TimeInterval, pred: @escaping () -> Bool) async -> Bool {
    let deadline = Date().addingTimeInterval(seconds)
    while Date() < deadline {
      if pred() { return true }
      try? await Task.sleep(nanoseconds: 50_000_000)
    }
    return pred()
  }
}
