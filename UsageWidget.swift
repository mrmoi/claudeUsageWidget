import Cocoa

struct Rec { let src: String; let ts: Date; let model: String; let inp: Int; let out: Int; let cw: Int; let cr: Int
  var total: Int { inp + out + cw + cr }
  var cost: Double {
    let (pi, po) = price(model)  // USD per million tokens; cache write = 1.25x input, cache read = 0.1x input
    return (Double(inp) * pi + Double(out) * po + Double(cw) * pi * 1.25 + Double(cr) * pi * 0.1) / 1e6
  } }

// Approximate list prices (input, output) per MTok, matched by model-name substring. Update as pricing changes.
func price(_ model: String) -> (Double, Double) {
  let m = model.lowercased()
  if m.contains("opus-4-1") || m.contains("opus-4-2") || m.contains("opus-4-0") || m == "claude-opus-4" { return (15, 75) }
  if m.contains("opus") { return (5, 25) }
  if m.contains("sonnet") { return (3, 15) }
  if m.contains("haiku-3-5") { return (0.8, 4) }
  if m.contains("haiku-3") { return (0.25, 1.25) }
  if m.contains("haiku") { return (1, 5) }
  return (3, 15)  // unknown: assume Sonnet-class
}

// The Claude desktop app records the plan's "extra usage" figure (field `xu`) in plan-usage-history.json.
// Unit isn't documented, so it is shown as reported. It is plan-wide, not chat-specific.
func latestExtraUsage() -> (Double, Date)? {
  let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Application Support/Claude/plan-usage-history.json")
  guard let d = try? Data(contentsOf: url), let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any],
        let samples = o["samples"] as? [[String: Any]] else { return nil }
  var best: (Double, Date)?
  for x in samples {
    guard let t = (x["t"] as? NSNumber)?.doubleValue, let u = x["u"] as? [String: Any], let v = (u["xu"] as? NSNumber)?.doubleValue else { continue }
    let dt = Date(timeIntervalSince1970: t / 1000)
    if best == nil || dt > best!.1 { best = (v, dt) }
  }
  return best
}

func usd(_ x: Double) -> String { String(format: x >= 100 ? "$%.0f" : "$%.2f", x) }

func fmt(_ n: Int) -> String {
  let d = Double(n)
  if d >= 1e9 { return String(format: "%.2fB", d/1e9) }
  if d >= 1e6 { return String(format: "%.1fM", d/1e6) }
  if d >= 1e3 { return String(format: "%.1fK", d/1e3) }
  return "\(n)"
}

// Claude Code logs live in ~/.claude/projects; Cowork (Claude desktop agent mode) keeps the same JSONL format under
// ~/Library/Application Support/Claude/local-agent-mode-sessions/**/.claude/projects. Plain claude.ai chat usage is
// not stored locally, so it cannot be measured here.
func loadRecords(since: Date) -> [Rec] {
  let home = FileManager.default.homeDirectoryForCurrentUser
  return loadRecords(root: home.appendingPathComponent(".claude/projects"), src: "Code", since: since)
    + loadRecords(root: home.appendingPathComponent("Library/Application Support/Claude/local-agent-mode-sessions"), src: "Cowork", since: since)
}

func loadRecords(root: URL, src: String, since: Date) -> [Rec] {
  guard let en = FileManager.default.enumerator(at: root, includingPropertiesForKeys: [.contentModificationDateKey]) else { return [] }
  let iso = ISO8601DateFormatter(); iso.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
  let iso2 = ISO8601DateFormatter()
  var byId: [String: Rec] = [:]
  var anon: [Rec] = []
  for case let url as URL in en where url.pathExtension == "jsonl" && (src == "Code" || url.path.contains("/.claude/projects/")) {
    if let m = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate, m < since { continue }
    guard let data = try? Data(contentsOf: url), let text = String(data: data, encoding: .utf8) else { continue }
    for line in text.split(separator: "\n") where line.contains("\"usage\"") {
      guard let o = try? JSONSerialization.jsonObject(with: Data(line.utf8)) as? [String: Any],
            let msg = o["message"] as? [String: Any], let u = msg["usage"] as? [String: Any],
            let tss = o["timestamp"] as? String, let ts = iso.date(from: tss) ?? iso2.date(from: tss), ts >= since
      else { continue }
      let model = msg["model"] as? String ?? "unknown"
      if model == "<synthetic>" { continue }
      func i(_ k: String) -> Int { (u[k] as? NSNumber)?.intValue ?? 0 }
      let r = Rec(src: src, ts: ts, model: model, inp: i("input_tokens"), out: i("output_tokens"),
                  cw: i("cache_creation_input_tokens"), cr: i("cache_read_input_tokens"))
      if let id = msg["id"] as? String { byId[id] = r } else { anon.append(r) }  // streamed duplicates: keep last
    }
  }
  return Array(byId.values) + anon
}

final class App: NSObject, NSApplicationDelegate {
  let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
  var timer: Timer?

  func applicationDidFinishLaunching(_ n: Notification) {
    item.button?.title = "Claude …"
    refresh()
    timer = Timer.scheduledTimer(withTimeInterval: 60, repeats: true) { [weak self] _ in self?.refresh() }
    RunLoop.main.add(timer!, forMode: .common)
  }

  @objc func refresh() {
    DispatchQueue.global(qos: .utility).async {
      let cal = Calendar.current
      let now = Date()
      let sod = cal.startOfDay(for: now)
      let week = cal.date(byAdding: .day, value: -6, to: sod)!
      let since = min(week, cal.dateInterval(of: .month, for: now)!.start)  // need the whole month and the last 7 days
      let recs = loadRecords(since: since)
      DispatchQueue.main.async { self.render(recs, now: now, sod: sod) }
    }
  }

  func render(_ recs: [Rec], now: Date, sod: Date) {
    let cal = Calendar.current
    let som = cal.dateInterval(of: .month, for: now)!.start
    let weekStart = cal.date(byAdding: .day, value: -6, to: sod)!
    let month = recs.filter { $0.ts >= som }
    let all = recs
    let recs = all.filter { $0.ts >= weekStart }  // 7-day views below
    let today = recs.filter { $0.ts >= sod }
    let fiveH = recs.filter { $0.ts >= now.addingTimeInterval(-5*3600) }
    let sum = { (r: [Rec]) in r.reduce(0) { $0 + $1.total } }
    // Cache reads are cheap and dwarf everything else; headline uses non-cache-read tokens.
    let work = { (r: [Rec]) in r.reduce(0) { $0 + $1.inp + $1.out + $1.cw } }
    let cost = { (r: [Rec]) in r.reduce(0.0) { $0 + $1.cost } }
    item.button?.title = "Claude \(fmt(work(today))) · \(usd(cost(today)))"

    let m = NSMenu()
    func add(_ s: String, bold: Bool = false) {
      let mi = NSMenuItem(title: s, action: nil, keyEquivalent: "")
      mi.attributedTitle = NSAttributedString(string: s, attributes: [
        .font: bold ? NSFont.boldSystemFont(ofSize: 13) : NSFont.monospacedSystemFont(ofSize: 12, weight: .regular)])
      m.addItem(mi)
    }
    add("Claude usage (tokens, est. cost)", bold: true)
    add("Last 5h  \(fmt(work(fiveH)))  \(usd(cost(fiveH)))  (+\(fmt(sum(fiveH) - work(fiveH))) cache reads)")
    add("Today    \(fmt(work(today)))  \(usd(cost(today)))  (+\(fmt(sum(today) - work(today))) cache reads)")
    add("7 days   \(fmt(work(recs)))  \(usd(cost(recs)))  (+\(fmt(sum(recs) - work(recs))) cache reads)")
    let mf = DateFormatter(); mf.dateFormat = "MMMM"
    add("\(mf.string(from: now).padding(toLength: 10, withPad: " ", startingAt: 0))\(fmt(work(month)))  \(usd(cost(month)))  (+\(fmt(sum(month) - work(month))) cache reads)")
    m.addItem(.separator())
    add("By product (7 days | month)", bold: true)
    for src in ["Code", "Cowork"] {
      let r7 = recs.filter { $0.src == src }, rt = today.filter { $0.src == src }, rm = month.filter { $0.src == src }
      add("\(src.padding(toLength: 7, withPad: " ", startingAt: 0)) today \(fmt(work(rt))) \(usd(cost(rt)))  7d \(fmt(work(r7))) \(usd(cost(r7)))  mo \(fmt(work(rm))) \(usd(cost(rm)))")
    }
    if let (xu, t) = latestExtraUsage() {
      let tf = DateFormatter(); tf.dateFormat = "MMM d, h:mm a"
      add("Plan extra usage \(String(format: "%.2f", xu))  (as of \(tf.string(from: t)))")
    }
    add("Chat tokens n/a (claude.ai chat isn't logged locally)")
    m.addItem(.separator())
    add("Per day", bold: true)
    let df = DateFormatter(); df.dateFormat = "EEE MMM d"
    var days: [(Date, Int, Double)] = []
    for k in (0..<7).reversed() {
      let d0 = cal.date(byAdding: .day, value: -k, to: sod)!
      let d1 = cal.date(byAdding: .day, value: 1, to: d0)!
      let dr = recs.filter { $0.ts >= d0 && $0.ts < d1 }
      days.append((d0, work(dr), cost(dr)))
    }
    let mx = max(days.map { $0.1 }.max() ?? 1, 1)
    for (d, v, c) in days {
      let bar = String(repeating: "█", count: Int(Double(v) / Double(mx) * 12)).padding(toLength: 12, withPad: " ", startingAt: 0)
      let tok = String(repeating: " ", count: max(0, 7 - fmt(v).count)) + fmt(v)
      let cs = String(repeating: " ", count: max(0, 7 - usd(c).count)) + usd(c)
      add(df.string(from: d).padding(toLength: 10, withPad: " ", startingAt: 0) + " " + bar + " " + tok + " " + cs)
    }
    m.addItem(.separator())
    add("By model (7 days)", bold: true)
    let byModel = Dictionary(grouping: recs, by: { $0.model }).mapValues { (work($0), cost($0)) }.sorted { $0.value.1 > $1.value.1 }
    for (k, v) in byModel where v.0 > 0 { add("\(k)  \(fmt(v.0))  \(usd(v.1))") }
    m.addItem(.separator())
    let r = NSMenuItem(title: "Refresh", action: #selector(refresh), keyEquivalent: "r"); r.target = self; m.addItem(r)
    m.addItem(NSMenuItem(title: "Quit", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q"))
    item.menu = m
  }
}

let app = NSApplication.shared
app.setActivationPolicy(.accessory)
let delegate = App()
app.delegate = delegate
app.run()
