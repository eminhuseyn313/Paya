import SwiftUI
#if canImport(SceneKit) && os(iOS)
import SceneKit
import UIKit
#endif

// MARK: - 3D body model (drop-in)
//
// HOW TO TURN IT ON: add ONE file named `BodyMuscles.usdz` (or .scn) to the Paya target.
// Every muscle must be its own named mesh (e.g. "Pectoralis_major_L"). Names are matched
// by the keywords in `BodyModel3D.region(forNodeName:)`. Until the file is in the app,
// `BodyFigure` quietly shows the flat 2D figure, so nothing breaks.

enum BodyModel3D {
    static let resourceName = "BodyMuscles"

    static var url: URL? {
        for ext in ["usdz", "scn", "dae"] {
            if let u = Bundle.main.url(forResource: resourceName, withExtension: ext) { return u }
        }
        return nil
    }

    static var isAvailable: Bool { url != nil }

    /// Maps an anatomical mesh name to one of Paya's muscle regions. Order matters:
    /// specific names first ("biceps femoris" is a hamstring, not a biceps).
    static func region(forNodeName raw: String) -> BodyRegion? {
        let n = raw.lowercased().replacingOccurrences(of: "_", with: " ").replacingOccurrences(of: "-", with: " ")
        let table: [([String], BodyRegion)] = [
            (["biceps femoris", "semitendinosus", "semimembranosus", "hamstring"], .hamstrings),
            (["gluteus", "glute"], .glutes),
            (["gastrocnemius", "soleus", "calf", "tibialis"], .calves),
            (["rectus femoris", "vastus", "quadriceps", "sartorius", "adductor", "gracilis"], .quads),
            (["pectoralis", "pectoral", "chest"], .chest),
            (["posterior deltoid", "rear delt", "deltoid posterior", "infraspinatus", "teres minor"], .rearDelts),
            (["deltoid", "delt"], .frontDelts),
            (["triceps"], .triceps),
            (["biceps", "brachialis", "coracobrachialis"], .biceps),
            (["brachioradialis", "flexor", "extensor", "pronator", "supinator", "forearm"], .forearms),
            (["rectus abdominis", "oblique", "abdominis", "serratus", "abs"], .abs),
            (["erector", "spinae", "lumbar", "multifidus", "quadratus lumborum"], .lowerBack),
            (["sternocleidomastoid", "platysma", "splenius", "scalene", "neck"], .neck),
            (["trapezius", "latissimus", "rhomboid", "teres major", "lats", "back"], .back)
        ]
        for (keys, region) in table where keys.contains(where: { n.contains($0) }) { return region }
        return nil
    }
}

/// Use this everywhere a flat figure is used today. 3D when the model file exists, 2D otherwise.
struct BodyFigure: View {
    let isFront: Bool
    let regionColors: [BodyRegion: Color]
    var fillOpacity: Double = 0.6
    var height: CGFloat = 340
    var onTapRegion: ((BodyRegion) -> Void)? = nil
    /// Picture under the glow for the flat figure (`.own` = the person's own body picture when they have one).
    var art: BodyArt = .standard
    /// Own render only: muscles drawn softer (the prototype's "az" level).
    var weakRegions: Set<BodyRegion> = []
    /// Own render only: 0...1 per muscle, how strong its glow is.
    var regionLevels: [BodyRegion: Double] = [:]

    var body: some View {
        #if canImport(SceneKit) && os(iOS)
        if BodyModel3D.isAvailable {
            Body3DView(isFront: isFront, regionColors: regionColors, onTapRegion: onTapRegion)
                .frame(maxWidth: .infinity)
                .frame(height: height)
                .accessibilityLabel(Tr.t("3D muscle map. Drag to turn."))
        } else {
            BodyFigureView(isFront: isFront, regionColors: regionColors, fillOpacity: fillOpacity,
                           height: height, onTapRegion: onTapRegion, art: art, weakRegions: weakRegions, regionLevels: regionLevels)
        }
        #else
        BodyFigureView(isFront: isFront, regionColors: regionColors, fillOpacity: fillOpacity,
                       height: height, onTapRegion: onTapRegion, art: art, weakRegions: weakRegions, regionLevels: regionLevels)
        #endif
    }
}

#if canImport(SceneKit) && os(iOS)

struct Body3DView: UIViewRepresentable {
    let isFront: Bool
    let regionColors: [BodyRegion: Color]
    var onTapRegion: ((BodyRegion) -> Void)? = nil

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.backgroundColor = .clear
        view.antialiasingMode = .multisampling4X
        view.allowsCameraControl = true
        view.defaultCameraController.interactionMode = .orbitTurntable
        view.defaultCameraController.inertiaEnabled = true
        view.autoenablesDefaultLighting = false

        let scene = SCNScene()
        let pivot = SCNNode()
        scene.rootNode.addChildNode(pivot)

        if let url = BodyModel3D.url, let loaded = try? SCNScene(url: url, options: nil) {
            let holder = SCNNode()
            for child in loaded.rootNode.childNodes { holder.addChildNode(child) }
            // Centre the model and scale it to a height of 2 units.
            let (minB, maxB) = holder.boundingBox
            let h = max(maxB.y - minB.y, 0.0001)
            let s = 2.0 / h
            holder.scale = SCNVector3(s, s, s)
            holder.position = SCNVector3(-(minB.x + maxB.x) / 2 * s, -(minB.y + maxB.y) / 2 * s, -(minB.z + maxB.z) / 2 * s)
            pivot.addChildNode(holder)

            // Give every muscle its own material so each can get its own heat colour.
            holder.enumerateHierarchy { node, _ in
                guard let geo = node.geometry else { return }
                let copy = geo.copy() as? SCNGeometry ?? geo
                copy.materials = copy.materials.map { ($0.copy() as? SCNMaterial) ?? $0 }
                node.geometry = copy
                if let name = node.name ?? node.parent?.name, let region = BodyModel3D.region(forNodeName: name) {
                    context.coordinator.muscleNodes.append((node, region))
                }
            }
        }

        let camera = SCNNode()
        camera.camera = SCNCamera()
        camera.camera?.fieldOfView = 38
        camera.position = SCNVector3(0, 0, 4.4)
        scene.rootNode.addChildNode(camera)

        let key = SCNNode(); key.light = SCNLight(); key.light?.type = .omni
        key.light?.intensity = 900; key.position = SCNVector3(2, 3, 5)
        scene.rootNode.addChildNode(key)
        let fill = SCNNode(); fill.light = SCNLight(); fill.light?.type = .ambient
        fill.light?.intensity = 500
        scene.rootNode.addChildNode(fill)

        view.scene = scene
        view.pointOfView = camera
        context.coordinator.view = view
        context.coordinator.pivot = pivot

        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.tapped(_:)))
        tap.delegate = context.coordinator
        view.addGestureRecognizer(tap)
        return view
    }

    func updateUIView(_ view: SCNView, context: Context) {
        let c = context.coordinator
        c.onTapRegion = onTapRegion
        c.apply(colors: regionColors)
        if c.lastFront != isFront {
            c.lastFront = isFront
            c.pivot?.runAction(SCNAction.rotateTo(x: 0, y: isFront ? 0 : .pi, z: 0, duration: 0.45, usesShortestUnitArc: true))
        }
    }

    final class Coordinator: NSObject, UIGestureRecognizerDelegate {
        weak var view: SCNView?
        var pivot: SCNNode?
        var muscleNodes: [(SCNNode, BodyRegion)] = []
        var onTapRegion: ((BodyRegion) -> Void)?
        var lastFront: Bool?

        func apply(colors: [BodyRegion: Color]) {
            for (node, region) in muscleNodes {
                let ui: UIColor
                if let c = colors[region] { ui = UIColor(c) } else { ui = UIColor(white: 0.78, alpha: 1) }
                let hot = colors[region] != nil
                for m in node.geometry?.materials ?? [] {
                    m.diffuse.contents = ui
                    m.emission.contents = hot ? ui.withAlphaComponent(0.25) : UIColor.black
                    m.lightingModel = .blinn
                }
            }
        }

        @objc func tapped(_ g: UITapGestureRecognizer) {
            guard let view, let onTapRegion else { return }
            let hits = view.hitTest(g.location(in: view), options: [.searchMode: SCNHitTestSearchMode.closest.rawValue])
            for hit in hits {
                var node: SCNNode? = hit.node
                while let n = node {
                    if let r = muscleNodes.first(where: { $0.0 === n })?.1 { onTapRegion(r); return }
                    node = n.parent
                }
            }
        }

        func gestureRecognizer(_ a: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith b: UIGestureRecognizer) -> Bool { true }
    }
}

#endif
