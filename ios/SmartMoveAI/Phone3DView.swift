import SwiftUI
import SceneKit
import UIKit
import simd

/// Téléphone en 3D (SceneKit) qui prend l'orientation calculée.
/// Axes du téléphone : x à droite, y vers le haut de l'écran, z sort de l'écran.
struct Phone3DView: UIViewRepresentable {
    /// quaternion w, x, y, z
    let q: (Float, Float, Float, Float)

    final class Coordinator {
        let scene = SCNScene()
        let phone = SCNNode()
    }

    func makeCoordinator() -> Coordinator {
        let c = Coordinator()
        let scene = c.scene

        // Lumières
        let amb = SCNNode(); amb.light = SCNLight(); amb.light?.type = .ambient; amb.light?.intensity = 600
        scene.rootNode.addChildNode(amb)
        let dir = SCNNode(); dir.light = SCNLight(); dir.light?.type = .directional; dir.light?.intensity = 800
        dir.eulerAngles = SCNVector3(-0.9, 0.6, 0)
        scene.rootNode.addChildNode(dir)

        // Caméra
        let cam = SCNNode(); cam.camera = SCNCamera(); cam.camera?.fieldOfView = 38
        cam.position = SCNVector3(2.6, 2.2, 3.2)
        cam.look(at: SCNVector3(0, 0, 0))
        scene.rootNode.addChildNode(cam)

        // Sol
        let floor = SCNNode(geometry: SCNCylinder(radius: 1.3, height: 0.01))
        floor.geometry?.firstMaterial?.diffuse.contents = UIColor(red: 0.85, green: 0.89, blue: 0.98, alpha: 1)
        floor.position = SCNVector3(0, -1.1, 0)
        scene.rootNode.addChildNode(floor)

        // Le monde des capteurs a z vers le haut ; SceneKit a y vers le haut
        let holder = SCNNode()
        holder.eulerAngles = SCNVector3(-Float.pi / 2, 0, 0)
        scene.rootNode.addChildNode(holder)

        // Téléphone : SCNBox -> matériaux dans l'ordre avant(+z), droite, arrière, gauche, haut, bas
        let box = SCNBox(width: 0.72, height: 1.48, length: 0.09, chamferRadius: 0.05)
        func mat(_ contents: Any) -> SCNMaterial { let m = SCNMaterial(); m.diffuse.contents = contents; return m }
        let side = UIColor(red: 0.2, green: 0.25, blue: 0.33, alpha: 1)
        box.materials = [mat(Phone3DView.screenImage()), mat(side), mat(UIColor(red: 0.12, green: 0.16, blue: 0.23, alpha: 1)),
                         mat(side), mat(side), mat(side)]
        c.phone.geometry = box

        // Axes x (rouge), y (vert), z (bleu)
        func axis(_ dir: SCNVector3, _ color: UIColor) {
            let cyl = SCNCylinder(radius: 0.015, height: 1.0)
            cyl.firstMaterial?.diffuse.contents = color
            cyl.firstMaterial?.lightingModel = .constant
            let n = SCNNode(geometry: cyl)
            n.position = SCNVector3(dir.x * 0.5, dir.y * 0.5, dir.z * 0.5)
            if dir.x != 0 { n.eulerAngles = SCNVector3(0, 0, -Float.pi / 2) }
            if dir.z != 0 { n.eulerAngles = SCNVector3(Float.pi / 2, 0, 0) }
            c.phone.addChildNode(n)
        }
        axis(SCNVector3(1, 0, 0), .systemRed)
        axis(SCNVector3(0, 1, 0), .systemGreen)
        axis(SCNVector3(0, 0, 1), .systemBlue)

        holder.addChildNode(c.phone)
        return c
    }

    func makeUIView(context: Context) -> SCNView {
        let v = SCNView()
        v.scene = context.coordinator.scene
        v.backgroundColor = .clear
        v.antialiasingMode = .multisampling4X
        v.allowsCameraControl = false
        return v
    }

    func updateUIView(_ uiView: SCNView, context: Context) {
        // SceneKit : simd_quatf(ix, iy, iz, r)
        context.coordinator.phone.simdOrientation = simd_quatf(ix: q.1, iy: q.2, iz: q.3, r: q.0)
    }

    /// Écran bleu avec le nom de l'appli et une encoche en haut
    static func screenImage() -> UIImage {
        let size = CGSize(width: 128, height: 256)
        return UIGraphicsImageRenderer(size: size).image { ctx in
            let colors = [UIColor(red: 0.23, green: 0.51, blue: 0.96, alpha: 1).cgColor,
                          UIColor(red: 0.11, green: 0.31, blue: 0.85, alpha: 1).cgColor]
            if let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors as CFArray, locations: [0, 1]) {
                ctx.cgContext.drawLinearGradient(g, start: .zero, end: CGPoint(x: 0, y: 256), options: [])
            }
            UIColor(red: 0.04, green: 0.09, blue: 0.25, alpha: 1).setFill()
            UIBezierPath(roundedRect: CGRect(x: 44, y: 10, width: 40, height: 10), cornerRadius: 5).fill()
            let p = NSMutableParagraphStyle(); p.alignment = .center
            let attrs: [NSAttributedString.Key: Any] = [.font: UIFont.boldSystemFont(ofSize: 20),
                                                        .foregroundColor: UIColor.white, .paragraphStyle: p]
            ("SmartMove\nAI" as NSString).draw(in: CGRect(x: 0, y: 100, width: 128, height: 60), withAttributes: attrs)
        }
    }
}
