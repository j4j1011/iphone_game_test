import SceneKit

/// Third-person follow camera WITH anti-clip (T017).
///
/// The anti-clip matters more here than in most games: hiding is pure
/// geometry (FR-033), so a camera that pokes through a wall lets the player
/// see what the wall is supposed to hide and silently breaks the whole
/// stealth mechanic (research.md R4, quickstart V6 step 5).
final class CameraController {

    let cameraNode: SCNNode
    private let scene: SCNScene

    /// Desired boom: behind and above the character.
    private let boomDistance: Float = 5.0
    private let boomHeight: Float = 3.2
    private let lookAheadHeight: Float = 0.8
    /// Keep this margin off any wall the boom ray hits.
    private let clipMargin: Float = 0.3

    init(scene: SCNScene) {
        self.scene = scene
        cameraNode = SCNNode()
        cameraNode.camera = SCNCamera()
        cameraNode.camera?.zNear = 0.1
        cameraNode.camera?.fieldOfView = 65
        scene.rootNode.addChildNode(cameraNode)
    }

    /// Follow `target`, keeping the camera out of occluder geometry.
    func update(targetPosition: SCNVector3, facing: Float) {
        let back = SCNVector3(sin(facing) * boomDistance,
                              boomHeight,
                              cos(facing) * boomDistance)
        let desired = SCNVector3(targetPosition.x + back.x,
                                 targetPosition.y + back.y,
                                 targetPosition.z + back.z)

        let anchor = SCNVector3(targetPosition.x,
                                targetPosition.y + lookAheadHeight,
                                targetPosition.z)

        // Ray from the character head to the desired camera spot; if a wall
        // is in between, pull the camera in front of the hit point.
        let hits = scene.rootNode.hitTestWithSegment(from: anchor, to: desired, options: [
            SCNHitTestOption.categoryBitMask.rawValue: SceneCategory.occluder,
            SCNHitTestOption.ignoreHiddenNodes.rawValue: true,
        ])
        var finalPosition = desired
        if let nearest = hits.first {
            let hit = nearest.worldCoordinates
            let dir = normalize(SCNVector3(hit.x - anchor.x, hit.y - anchor.y, hit.z - anchor.z))
            finalPosition = SCNVector3(hit.x - dir.x * clipMargin,
                                       hit.y - dir.y * clipMargin,
                                       hit.z - dir.z * clipMargin)
        }

        // Smooth follow, snap only on large jumps (floor change/teleport).
        let distance = length(SCNVector3(finalPosition.x - cameraNode.position.x,
                                         finalPosition.y - cameraNode.position.y,
                                         finalPosition.z - cameraNode.position.z))
        if distance > 6 {
            cameraNode.position = finalPosition
        } else {
            let t: Float = 0.25
            cameraNode.position = SCNVector3(
                cameraNode.position.x + (finalPosition.x - cameraNode.position.x) * t,
                cameraNode.position.y + (finalPosition.y - cameraNode.position.y) * t,
                cameraNode.position.z + (finalPosition.z - cameraNode.position.z) * t)
        }
        cameraNode.look(at: anchor)
    }

    private func normalize(_ v: SCNVector3) -> SCNVector3 {
        let len = length(v)
        guard len > 0.0001 else { return SCNVector3(0, 0, 1) }
        return SCNVector3(v.x / len, v.y / len, v.z / len)
    }

    private func length(_ v: SCNVector3) -> Float {
        sqrt(v.x * v.x + v.y * v.y + v.z * v.z)
    }
}
