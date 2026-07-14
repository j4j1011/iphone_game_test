import SceneKit
import UIKit

/// Placeholder cat/mouse bodies (T016). The size difference is gameplay-
/// relevant: the cat visibly cannot fit where the mouse goes (FR-019).
final class CharacterNode {

    let node: SCNNode
    let faction: Faction

    init(faction: Faction) {
        self.faction = faction
        node = SCNNode()
        node.name = "character-\(faction.rawValue)"
        node.categoryBitMask = SceneCategory.character

        let body: SCNGeometry
        switch faction {
        case .cat:
            body = SCNCapsule(capRadius: 0.35, height: 1.1)
            body.firstMaterial?.diffuse.contents = UIColor.systemGray
        case .mouse:
            body = SCNCapsule(capRadius: 0.15, height: 0.4)
            body.firstMaterial?.diffuse.contents = UIColor.systemBrown
        }
        let bodyNode = SCNNode(geometry: body)
        bodyNode.position.y = faction == .cat ? 0.55 : 0.2
        node.addChildNode(bodyNode)

        // Nose marker so the facing direction is readable at a glance.
        let nose = SCNNode(geometry: SCNSphere(radius: faction == .cat ? 0.09 : 0.05))
        nose.geometry?.firstMaterial?.diffuse.contents = UIColor.systemPink
        nose.position = SCNVector3(0, bodyNode.position.y, faction == .cat ? -0.38 : -0.18)
        node.addChildNode(nose)
    }

    /// Move to a GameCore transform. `yOffset` maps the floor index to
    /// scene height (HouseScene.yOffset(for:)).
    func apply(transform: Transform, yOffset: Float) {
        node.position = SCNVector3(Float(transform.position.x),
                                   yOffset,
                                   Float(transform.position.z))
        node.eulerAngles.y = Float(transform.facing)
    }
}
