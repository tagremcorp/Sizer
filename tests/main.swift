// Placement math checks: ./tests/run.sh
import AppKit
var failures = 0
func eq(_ a: CGRect, _ b: CGRect, _ name: String) {
    if Geometry.close(a, b, tol: 0.5) { print("ok   \(name)") } else { print("FAIL \(name): got \(a) want \(b)"); failures += 1 }
}
let area = CGRect(x: 0, y: 30, width: 2560, height: 1410)
let st = Settings.shared
for (a, want) in [
    (Action.left, CGRect(x: 0, y: 30, width: 1280, height: 1410)),
    (.right, CGRect(x: 1280, y: 30, width: 1280, height: 1410)),
    (.up, CGRect(x: 0, y: 30, width: 2560, height: 705)),
    (.down, CGRect(x: 0, y: 735, width: 2560, height: 705)),
    (.upperLeft, CGRect(x: 0, y: 30, width: 1280, height: 705)),
    (.upperRight, CGRect(x: 1280, y: 30, width: 1280, height: 705)),
    (.lowerLeft, CGRect(x: 0, y: 735, width: 1280, height: 705)),
    (.lowerRight, CGRect(x: 1280, y: 735, width: 1280, height: 705)),
    (.fullScreen, area),
] {
    eq(Geometry.rect(for: st.region(for: a)!, in: area, gap: 0), want, a.rawValue)
}
// 10px partition gap: 5px off each inner edge
eq(Geometry.rect(for: st.region(for: .left)!, in: area, gap: 10), CGRect(x: 0, y: 30, width: 1275, height: 1410), "Left gap 10")
eq(Geometry.rect(for: st.region(for: .lowerRight)!, in: area, gap: 10), CGRect(x: 1285, y: 740, width: 1275, height: 700), "Lower Right gap 10")
// center & clamp
eq(Geometry.centered(CGSize(width: 800, height: 600), in: area), CGRect(x: 880, y: 435, width: 800, height: 600), "Center")
eq(Geometry.clamp(CGRect(x: 2000, y: 1200, width: 800, height: 600), to: area), CGRect(x: 1760, y: 840, width: 800, height: 600), "Clamp")
// monitor moves: 2560x1410 -> 1920x1050 display to the right
let b = CGRect(x: 2560, y: 0, width: 1920, height: 1050)
eq(Geometry.translate(CGRect(x: 0, y: 30, width: 1280, height: 1410), from: area, to: b, proportional: true),
   CGRect(x: 2560, y: 0, width: 960, height: 1050), "Next Monitor proportional")
eq(Geometry.translate(CGRect(x: 1280, y: 30, width: 800, height: 600), from: area, to: b, proportional: false),
   CGRect(x: 3520, y: 0, width: 800, height: 600), "Next Monitor keep size")
// move on first trigger
let t = Geometry.rect(for: st.region(for: .right)!, in: area, gap: 0)
eq(Geometry.movedOnly(CGRect(x: 300, y: 200, width: 800, height: 600), region: st.region(for: .right)!, area: area, target: t),
   CGRect(x: 1760, y: 200, width: 800, height: 600), "Right move-only (keeps y)")
eq(Geometry.movedOnly(CGRect(x: 300, y: 200, width: 800, height: 600), region: st.region(for: .down)!, area: area, target: Geometry.rect(for: st.region(for: .down)!, in: area, gap: 0)),
   CGRect(x: 300, y: 840, width: 800, height: 600), "Down move-only (keeps x)")
eq(Geometry.movedOnly(CGRect(x: 300, y: 200, width: 800, height: 600), region: st.region(for: .upperLeft)!, area: area, target: Geometry.rect(for: st.region(for: .upperLeft)!, in: area, gap: 0)),
   CGRect(x: 0, y: 30, width: 800, height: 600), "Upper Left move-only")
print(failures == 0 ? "ALL PASSED" : "\(failures) FAILED")
exit(failures == 0 ? 0 : 1)
