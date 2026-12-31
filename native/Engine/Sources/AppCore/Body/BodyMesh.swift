import Foundation

/* THE BODY the exercise figures are drawn with: a man's and a woman's, one mesh each (tools/body/app-mesh.py
   writes them, the app carries them in Resources/Body). BodyPose bends it to a figure's joints and BodyDraw
   lights it. All of it is plain Swift, so every movement can be drawn and looked at away from a phone. */

typealias P3 = SIMD3<Float>

@inline(__always) func dot(_ a: P3, _ b: P3) -> Float { a.x * b.x + a.y * b.y + a.z * b.z }
@inline(__always) func cross(_ a: P3, _ b: P3) -> P3 { P3(a.y * b.z - a.z * b.y, a.z * b.x - a.x * b.z, a.x * b.y - a.y * b.x) }
@inline(__always) func length(_ a: P3) -> Float { dot(a, a).squareRoot() }
@inline(__always) func unit(_ a: P3) -> P3 { let l = length(a); return l > 1e-9 ? a / l : a }
@inline(__always) func lerp(_ a: P3, _ b: P3, _ t: Float) -> P3 { a + (b - a) * t }
@inline(__always) func smooth(_ a: Float, _ b: Float, _ v: Float) -> Float { let t = min(1, max(0, (v - a) / (b - a))); return t * t * (3 - 2 * t) }
/// b with its part along a taken out.
@inline(__always) func off(_ b: P3, _ a: P3) -> P3 { b - a * dot(a, b) }

/// Three columns: where the x, y and z axes go.
struct Mat3 {
    var x = P3(1, 0, 0), y = P3(0, 1, 0), z = P3(0, 0, 1)
    @inline(__always) static func * (m: Mat3, v: P3) -> P3 { m.x * v.x + m.y * v.y + m.z * v.z }
    static func * (a: Mat3, b: Mat3) -> Mat3 { Mat3(x: a * b.x, y: a * b.y, z: a * b.z) }
    var t: Mat3 { Mat3(x: P3(x.x, y.x, z.x), y: P3(x.y, y.y, z.y), z: P3(x.z, y.z, z.z)) }
    static func turn(_ axis: P3, _ a: Float) -> Mat3 {
        let u = unit(axis), c = cos(a), s = sin(a), k = 1 - c
        return Mat3(x: P3(c + u.x * u.x * k, u.y * u.x * k + u.z * s, u.z * u.x * k - u.y * s),
                    y: P3(u.x * u.y * k - u.z * s, c + u.y * u.y * k, u.z * u.y * k + u.x * s),
                    z: P3(u.x * u.z * k + u.y * s, u.y * u.z * k - u.x * s, c + u.z * u.z * k))
    }
    /// The shortest turn from one direction to another.
    static func arc(_ a: P3, _ b: P3) -> Mat3 {
        let u = unit(a), v = unit(b), n = cross(u, v), s = length(n), c = dot(u, v)
        if s < 1e-6 { return c > 0 ? Mat3() : turn(abs(u.x) < 0.9 ? cross(u, P3(1, 0, 0)) : cross(u, P3(0, 1, 0)), .pi) }
        return turn(n, atan2(s, c))
    }
    /// y along `along`, z as near `front` as it can be.
    static func frame(_ along: P3, _ front: P3) -> Mat3 {
        let y = unit(along); var z = off(front, y)
        if length(z) < 1e-4 { z = off(abs(y.x) < 0.9 ? P3(1, 0, 0) : P3(0, 0, 1), y) }
        z = unit(z)
        return Mat3(x: cross(y, z), y: y, z: z)
    }
    /// Part of the way from one turn to another.
    static func mix(_ a: Mat3, _ b: Mat3, _ k: Float) -> Mat3 {
        let r = b * a.t, c = max(-1, min(1, (r.x.x + r.y.y + r.z.z - 1) / 2)), an = acos(c)
        if an < 1e-4 { return b }
        let ax = P3(r.y.z - r.z.y, r.z.x - r.x.z, r.x.y - r.y.x)
        return length(ax) < 1e-5 ? (k < 0.5 ? a : b) : turn(ax, an * k) * a
    }
    /// Longer or shorter along one direction.
    static func stretch(_ along: P3, _ k: Float) -> Mat3 {
        let u = unit(along), g = k - 1
        return Mat3(x: P3(1, 0, 0) + u * (u.x * g), y: P3(0, 1, 0) + u * (u.y * g), z: P3(0, 0, 1) + u * (u.z * g))
    }
}

public final class BodyMesh: @unchecked Sendable {
    enum Bone { // the order app-mesh.py writes: ten down the middle, then 24 a side
        static let root = 0, spine = 1, neck = 6, head = 9
        static let clavicle = 0, upperarm = 1, forearm = 3, wrist = 5, thigh = 6, shin = 8, foot = 10, toe = 11, finger = 12
        static func side(_ s: Int, _ b: Int) -> Int { 10 + s * 24 + b }   // s: 0 left, 1 right
        static let count = 58, eye = 58, thumb = 60
    }
    let bones: [P3], rest: [P3], quads: [SIMD4<UInt16>], restNormals: [P3], wear: [Float]
    let boneOf: [SIMD4<UInt8>], weight: [SIMD4<Float>]
    let edges: [SIMD2<Int32>], degree: [Float], restEdge: [Float]
    /// How much of each vertex is arm, and whether it may be eased where a joint bends hard.
    let arm: [Float], easy: [Bool]
    let fine: Fine

    /// One step of smoothing (Catmull and Clark's): the same body with four times the faces.
    struct Fine {
        var edges: [SIMD2<Int32>] = [], edgeFaces: [SIMD2<Int32>] = [], quads: [SIMD4<Int32>] = [], valence: [Float] = []
    }

    public init?(_ d: Data) {
        let b = [UInt8](d)
        guard b.count > 16, b[0] == 0x55, b[1] == 0x54, b[2] == 0x42, b[3] == 0x31 else { return nil }
        func u32(_ o: Int) -> Int { Int(b[o]) | Int(b[o + 1]) << 8 | Int(b[o + 2]) << 16 | Int(b[o + 3]) << 24 }
        let n = u32(4), q = u32(8), j = u32(12)
        guard n > 0, n < 65536, q > 0, j == Bone.count + 4, b.count == 16 + j * 12 + n * 12 + q * 8 + n * 9 else { return nil }
        func f(_ o: Int) -> Float { Float(bitPattern: UInt32(u32(o))) }
        func p(_ o: Int) -> P3 { P3(f(o), f(o + 4), f(o + 8)) }
        var o = 16
        bones = (0..<j).map { p(o + $0 * 12) }; o += j * 12
        let rest = (0..<n).map { p(o + $0 * 12) }; o += n * 12
        let quads = (0..<q).map { i -> SIMD4<UInt16> in
            func s(_ k: Int) -> UInt16 { UInt16(b[o + i * 8 + k * 2]) | UInt16(b[o + i * 8 + k * 2 + 1]) << 8 }
            return SIMD4(s(0), s(1), s(2), s(3))
        }; o += q * 8
        guard quads.allSatisfy({ Int($0.max()) < n }) else { return nil }
        let boneOf = (0..<n).map { SIMD4(b[o + $0 * 4], b[o + $0 * 4 + 1], b[o + $0 * 4 + 2], b[o + $0 * 4 + 3]) }; o += n * 4
        guard boneOf.allSatisfy({ Int($0.max()) < Bone.count }) else { return nil }
        let weight = (0..<n).map { SIMD4(Float(b[o + $0 * 4]), Float(b[o + $0 * 4 + 1]), Float(b[o + $0 * 4 + 2]), Float(b[o + $0 * 4 + 3])) / 255 }; o += n * 4
        wear = (0..<n).map { Float(b[o + $0]) / 255 }
        self.rest = rest; self.quads = quads; self.boneOf = boneOf; self.weight = weight
        restNormals = Self.normals(rest, quads)

        var seen: [UInt32: Int32] = [:], fe = Fine()
        seen.reserveCapacity(q * 2)
        fe.quads.reserveCapacity(q * 4)
        fe.valence = [Float](repeating: 0, count: n)
        var ids = [SIMD4<Int32>](repeating: .zero, count: q)
        for (i, c) in quads.enumerated() {
            for k in 0..<4 {
                let a = c[k], z = c[(k + 1) % 4], key = UInt32(min(a, z)) << 16 | UInt32(max(a, z))
                if let e = seen[key] { ids[i][k] = e; fe.edgeFaces[Int(e)][1] = Int32(i) }
                else { let e = Int32(fe.edges.count); seen[key] = e; ids[i][k] = e; fe.edges.append([Int32(min(a, z)), Int32(max(a, z))]); fe.edgeFaces.append([Int32(i), -1]) }
            }
        }
        for e in fe.edges where e[0] != e[1] { fe.valence[Int(e[0])] += 1; fe.valence[Int(e[1])] += 1 }
        let en = Int32(n), fn = Int32(n + fe.edges.count)
        for (i, c) in quads.enumerated() {
            for k in 0..<4 { fe.quads.append([Int32(c[k]), en + ids[i][k], fn + Int32(i), en + ids[i][(k + 3) % 4]]) }
        }
        fine = fe
        edges = fe.edges.filter { $0[0] != $0[1] }; degree = fe.valence.map { max(1, $0) }
        restEdge = edges.map { length(rest[Int($0[0])] - rest[Int($0[1])]) }
        let arms = Set([0, 1].flatMap { s in (Bone.upperarm...Bone.wrist).map { Bone.side(s, $0) } + (0..<12).map { Bone.side(s, Bone.finger + $0) } })
        arm = (0..<n).map { i in (0..<4).reduce(Float(0)) { $0 + (arms.contains(Int(boneOf[i][$1])) ? weight[i][$1] : 0) } }
        easy = rest.map { $0.y < 0.86 && abs($0.x) < 0.30 }
    }

    static func normals(_ p: [P3], _ quads: [SIMD4<UInt16>]) -> [P3] {
        var n = [P3](repeating: .zero, count: p.count)
        for c in quads {
            let v = cross(p[Int(c[2])] - p[Int(c[0])], p[Int(c[3])] - p[Int(c[1])])
            for k in 0..<4 { n[Int(c[k])] += v }
        }
        return n.map(unit)
    }

    // MARK: what a movement works, as places on the body at rest

    private let lock = NSLock()
    private var zones: [String: [Float]] = [:]

    /// How lit each vertex is for one of the figures' areas (0...1).
    func zone(_ area: String) -> [Float] {
        lock.lock(); defer { lock.unlock() }
        if let z = zones[area] { return z }
        let z = (0..<rest.count).map { i in Self.lit(area, rest[i], restNormals[i], arm[i]) }
        zones[area] = z
        return z
    }

    private static func lit(_ area: String, _ p: P3, _ n: P3, _ arm: Float) -> Float {
        func at(_ v: Float, _ c: Float, _ w: Float) -> Float { let d = (v - c) / w; return exp(-d * d) }
        let ax = abs(p.x), y = p.y, trunk = 1 - arm, leg: Float = y < 0.51 && ax < 0.17 ? 1 - arm : 0
        let front = smooth(-0.05, 0.55, n.z), back = smooth(-0.05, 0.55, -n.z), outer = smooth(-0.1, 0.7, n.x * (p.x < 0 ? -1 : 1))
        switch area {
        case "quads_knees": return leg * at(y, 0.385, 0.095) * smooth(-0.15, 0.45, n.z)
        case "hamstrings": return leg * at(y, 0.39, 0.09) * back
        case "calves": return leg * at(y, 0.205, 0.06) * smooth(-0.2, 0.5, -n.z)
        case "ankles": return leg * at(y, 0.055, 0.045)
        case "adductors": return leg * at(y, 0.42, 0.07) * smooth(-0.05, 0.6, -n.x * (p.x < 0 ? -1 : 1))
        case "glutes": return trunk * at(y, 0.515, 0.055) * smooth(0, 0.55, -n.z) * (ax < 0.15 ? 1 : 0)
        case "hips": return trunk * at(y, 0.505, 0.055) * max(front * smooth(0.015, 0.05, ax), outer) * (ax < 0.16 ? 1 : 0)
        case "lower_back": return trunk * at(y, 0.60, 0.05) * back
        case "thoracic": return trunk * at(y, 0.715, 0.085) * smooth(-0.2, 0.4, -n.z)
        case "core": return trunk * at(y, 0.615, 0.07) * smooth(0, 0.55, n.z)
        case "chest": return trunk * at(y, 0.742, 0.045) * smooth(0.05, 0.55, n.z) * (ax < 0.14 ? 1 : 0)
        case "neck": return trunk * at(y, 0.862, 0.03)
        case "shoulders": return at(ax, 0.138, 0.045) * at(y, 0.79, 0.05)
        case "side_delts": return at(ax, 0.145, 0.04) * at(y, 0.785, 0.045) * smooth(-0.3, 0.4, outer * 2 - 1)
        case "rear_delts": return at(ax, 0.13, 0.05) * at(y, 0.785, 0.05) * smooth(-0.1, 0.5, -n.z)
        case "triceps": return arm * at(ax, 0.170, 0.045) * smooth(-0.15, 0.45, -n.z)
        case "biceps": return arm * at(ax, 0.170, 0.040) * smooth(-0.15, 0.45, n.z)
        case "forearms": return arm * at(ax, 0.238, 0.035)
        default: return 0
        }
    }
}
