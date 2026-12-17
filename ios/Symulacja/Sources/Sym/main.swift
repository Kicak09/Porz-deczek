import Foundation
import PorzadekCore
let inURL = URL(fileURLWithPath: CommandLine.arguments[1])
let outURL = URL(fileURLWithPath: CommandLine.arguments[2])
let personas = try JSONSerialization.jsonObject(with: Data(contentsOf: inURL)) as! [String: [String: Any]]
var result: [String: Any] = [:]
let fm = FileManager.default
let df = DateFormatter(); df.locale = Locale(identifier: "en_US_POSIX"); df.dateFormat = "yyyy-MM-dd"
for (name, p) in personas.sorted(by: { $0.key < $1.key }) {
    let root = fm.temporaryDirectory.appendingPathComponent("sym-\(name)")
    try? fm.removeItem(at: root)
    for f in p["pliki"] as! [[String: String]] {
        let u = root.appendingPathComponent(f["s"]!)
        try fm.createDirectory(at: u.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data(repeating: 32, count: 64).write(to: u)
        try fm.setAttributes([.modificationDate: df.date(from: f["d"]!)!], ofItemAtPath: u.path)
    }
    var prof = Profile.studentBezNumerow
    if name.hasPrefix("02") { prof.nazwy["aplikacje"] = "Kod i aplikacje" }
    let s = Scanner(root: root, rootName: name, struktura: prof.struktura).scan()
    let plan = AutoPlanner.plan(for: s, profile: prof)
    let roles = AutoPlanner.folders(for: s, profile: prof)
    let fs = FS(root: root)
    var c = Compiler.compile(scan: s, plan: plan, fs: fs)
    var ovs: [String: Override] = [:]
    for op in c.ops where op.kind == .folder && !op.src.contains("/") && op.decyzja == "PRZENIES_W_CALOSCI" { ovs[op.id] = Override(zostaw: true) }
    if !ovs.isEmpty { c = Compiler.compile(scan: s, plan: plan, fs: fs, overrides: ovs) }
    result[name] = [
        "bledy": c.bledy, "role": Dictionary(uniqueKeysWithValues: roles.map { ($0.key.rawValue, $0.value) }), "reguly": plan.reguly.filter { $0.id.hasPrefix("T") }.map { "\($0.cel) <- \(($0.gdy.slowa ?? []).joined(separator: ","))" },
        "ops": c.ops.map { ["src": $0.src, "dst": $0.dst ?? "", "status": $0.status.rawValue, "kind": $0.kind.rawValue, "zrodlo": $0.zrodlo, "dec": $0.decyzja] },
        "foldery": s.foldery.map { ["s": $0.sciezka, "ochrona": $0.ochrona, "syg": $0.sygnaly.joined(separator: ",")] },
    ]
    try? fm.removeItem(at: root)
}
try JSONSerialization.data(withJSONObject: result, options: [.prettyPrinted, .sortedKeys]).write(to: outURL)
print("ok")
