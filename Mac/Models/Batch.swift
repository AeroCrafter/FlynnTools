import SceneKit

/// Merges a part's many small pieces into one mesh per material.
/// SceneKit's flattenedClone() lost nested transforms on these models (lenses and chips jumped to the origin), so this does it explicitly.
enum Batch {
    private final class Bucket { let material: SCNMaterial; var p: [Float] = [], n: [Float] = [], t: [Float] = [], i: [UInt32] = []; init(_ m: SCNMaterial) { material = m } }

    static func merge(_ root: SCNNode) -> SCNNode {
        let out = SCNNode(); out.name = root.name
        var buckets: [ObjectIdentifier: Bucket] = [:], order: [ObjectIdentifier] = []
        func visit(_ node: SCNNode, _ parent: simd_float4x4) {
            let world = parent * node.simdTransform
            if let g = node.geometry {
                // Only hand-built meshes and boxes expose reliable data. SceneKit's other shapes build lazily, so they stay as ordinary nodes.
                let plain = (type(of: g) == SCNGeometry.self || g is SCNBox) && node.renderingOrder == 0 && g.materials.allSatisfy { $0.transparency == 1 && $0.writesToDepthBuffer } && g.elements.allSatisfy { $0.primitiveType == .triangles }
                if plain, let pos = floats(g, .vertex, 3), let nor = floats(g, .normal, 3), !pos.isEmpty, nor.count == pos.count {
                    let count = pos.count / 3, uv = floats(g, .texcoord, 2) ?? [Float](repeating: 0, count: count * 2)
                    let m3 = simd_float3x3(SIMD3(world.columns.0.x, world.columns.0.y, world.columns.0.z), SIMD3(world.columns.1.x, world.columns.1.y, world.columns.1.z), SIMD3(world.columns.2.x, world.columns.2.y, world.columns.2.z)), nm = m3.inverse.transpose
                    for (k, e) in g.elements.enumerated() {
                        let mat = g.materials[k % max(g.materials.count, 1)], key = ObjectIdentifier(mat)
                        let b = buckets[key] ?? { let b = Bucket(mat); buckets[key] = b; order.append(key); return b }()
                        // Copy only the vertices this element uses.
                        var map = [UInt32](repeating: .max, count: count)
                        for v in indices(e) {
                            let v = Int(v); guard v < count else { continue }
                            if map[v] == .max {
                                map[v] = UInt32(b.p.count / 3)
                                let q = world * SIMD4(pos[v*3], pos[v*3+1], pos[v*3+2], 1), r = simd_normalize(nm * SIMD3(nor[v*3], nor[v*3+1], nor[v*3+2]))
                                b.p += [q.x, q.y, q.z]; b.n += [r.x, r.y, r.z]; b.t += [uv[v*2], uv[v*2+1]]
                            }
                            b.i.append(map[v])
                        }
                    }
                } else {
                    let c = SCNNode(geometry: g); c.simdTransform = world; c.renderingOrder = node.renderingOrder; out.addChildNode(c)
                }
            }
            for c in node.childNodes { visit(c, world) }
        }
        visit(root, matrix_identity_float4x4)
        for key in order {
            let b = buckets[key]!
            func source(_ d: [Float], _ s: SCNGeometrySource.Semantic, _ c: Int) -> SCNGeometrySource { SCNGeometrySource(data: d.withUnsafeBytes { Data($0) }, semantic: s, vectorCount: d.count / c, usesFloatComponents: true, componentsPerVector: c, bytesPerComponent: 4, dataOffset: 0, dataStride: c * 4) }
            let g = SCNGeometry(sources: [source(b.p, .vertex, 3), source(b.n, .normal, 3), source(b.t, .texcoord, 2)], elements: [SCNGeometryElement(indices: b.i, primitiveType: .triangles)])
            g.materials = [b.material]; out.addChildNode(SCNNode(geometry: g))
        }
        return out
    }

    private static func floats(_ g: SCNGeometry, _ s: SCNGeometrySource.Semantic, _ want: Int) -> [Float]? {
        guard let src = g.sources(for: s).first, src.usesFloatComponents, src.bytesPerComponent == 4, src.componentsPerVector >= want else { return nil }
        var out = [Float](); out.reserveCapacity(src.vectorCount * want)
        src.data.withUnsafeBytes { raw in for v in 0..<src.vectorCount { for c in 0..<want { out.append(raw.loadUnaligned(fromByteOffset: src.dataOffset + v * src.dataStride + c * 4, as: Float.self)) } } }
        return out
    }
    private static func indices(_ e: SCNGeometryElement) -> [UInt32] {
        let n = e.primitiveCount * 3
        return e.data.withUnsafeBytes { raw in (0..<n).map { i in switch e.bytesPerIndex { case 1: UInt32(raw.loadUnaligned(fromByteOffset: i, as: UInt8.self)); case 2: UInt32(raw.loadUnaligned(fromByteOffset: i * 2, as: UInt16.self)); default: raw.loadUnaligned(fromByteOffset: i * 4, as: UInt32.self) } } }
    }
}
