import simd

// the 3d chip the benchmark draws, for the cpu. ChipShader is the same scene for
// the gpu: keep the two in step, or they stop drawing the same picture
enum ChipScene {
    typealias V2 = SIMD2<Float>
    typealias V3 = SIMD3<Float>

    private static let pitch: Float = 0.23
    private static let gold = V3(1.0, 0.70, 0.16)
    private static let key = V3(0.424, 0.848, -0.318)

    private struct Hit {
        var distance: Float
        var thing: Int // 0 board, 1 body, 2 lid, 3 pins, 4 star
    }

    private struct Surface {
        var point: V3
        var normal: V3
        var color: V3
        var mirror: V3
    }

    @inline(__always)
    private static func box(_ p: V3, _ b: V3, _ r: Float) -> Float {
        let q = abs(p) - b + r
        return simd_length(simd_max(q, .zero)) + min(max(q.x, max(q.y, q.z)), 0) - r
    }

    private static let tip = V2(0.70, 0), inner = V2(0.111, 0.046), side = V2(0.205, 0.205)
    private static let edge1 = simd_normalize(V2(inner.y - tip.y, tip.x - inner.x))
    private static let edge2 = simd_normalize(V2(side.y - inner.y, inner.x - side.x))

    @inline(__always)
    private static func star(_ x: Float, _ z: Float) -> Float {
        var p = V2(Swift.abs(x), Swift.abs(z))
        if p.y > p.x { p = V2(p.y, p.x) }
        return p.y * inner.x < p.x * inner.y ? simd_dot(p - tip, edge1) : simd_dot(p - inner, edge2)
    }

    @inline(__always)
    private static func fold(_ p: V3) -> V3 {
        let x = Swift.abs(p.x), z = Swift.abs(p.z)
        return z > x ? V3(z, p.y, x) : V3(x, p.y, z)
    }

    @inline(__always)
    private static func map(_ p: V3) -> Hit {
        var best = Hit(distance: p.y, thing: 0)
        let around = box(p - V3(0, 0.3, 0), V3(2.1, 0.34, 2.1), 0)
        if around > 0.4 { return Hit(distance: min(p.y, around), thing: p.y < around ? 0 : 1) }

        var d = box(p - V3(0, 0.33, 0), V3(1.5, 0.17, 1.5), 0.05)
        if d < best.distance { best = Hit(distance: d, thing: 1) }
        d = box(p - V3(0, 0.52, 0), V3(1.06, 0.06, 1.06), 0.035)
        if d < best.distance { best = Hit(distance: d, thing: 2) }
        d = max(star(p.x, p.z), Swift.abs(p.y - 0.59) - 0.022)
        if d < best.distance { best = Hit(distance: d, thing: 4) }

        var q = fold(p)
        q.z -= (simd_clamp((q.z / pitch - 0.5).rounded(), 0, 5) + 0.5) * pitch
        d = box(q - V3(1.60, 0.33, 0), V3(0.17, 0.028, 0.066), 0.018)
        d = min(d, box(q - V3(1.755, 0.19, 0), V3(0.030, 0.165, 0.066), 0.018))
        d = min(d, box(q - V3(1.88, 0.036, 0), V3(0.15, 0.030, 0.066), 0.018))
        if d < best.distance { best = Hit(distance: d, thing: 3) }
        return best
    }

    private static func march(_ ro: V3, _ rd: V3, steps: Int, far: Float) -> Hit? {
        var t: Float = 0.02
        for _ in 0..<steps {
            let h = map(ro + rd * t)
            if h.distance < 0.0007 * t + 0.0002 { return Hit(distance: t, thing: h.thing) }
            t += h.distance * 0.92
            if t > far { break }
        }
        return nil
    }

    private static func normal(_ p: V3) -> V3 {
        let e: Float = 0.0012
        let a = V3(e, -e, -e), b = V3(-e, -e, e), c = V3(-e, e, -e), d = V3(e, e, e)
        return simd_normalize(a * map(p + a).distance + b * map(p + b).distance +
                              c * map(p + c).distance + d * map(p + d).distance)
    }

    private static func shadow(_ ro: V3) -> Float {
        var light: Float = 1, t: Float = 0.03
        for _ in 0..<28 {
            let h = map(ro + key * t).distance
            light = min(light, 9 * h / t)
            if light < 0.01 { break }
            t += simd_clamp(h, 0.02, 0.25)
            if t > 4 { break }
        }
        return simd_clamp(light, 0, 1)
    }

    private static func occlusion(_ p: V3, _ n: V3) -> Float {
        var sum: Float = 0, weight: Float = 1
        for i in 1...4 {
            let h = 0.07 * Float(i)
            sum += (h - map(p + n * h).distance) * weight
            weight *= 0.7
        }
        return simd_clamp(1 - 2.2 * sum, 0, 1)
    }

    @inline(__always)
    private static func fract(_ v: Float) -> Float { v - v.rounded(.down) }

    @inline(__always)
    private static func hash(_ x: Float, _ y: Float) -> Float {
        var q = V3(fract(x * 0.1031), fract(y * 0.1031), fract(x * 0.1031))
        q += simd_dot(q, V3(q.y, q.z, q.x) + 33.33)
        return fract((q.x + q.y) * q.z)
    }

    @inline(__always)
    private static func step(_ a: Float, _ b: Float, _ x: Float) -> Float {
        let t = simd_clamp((x - a) / (b - a), 0, 1)
        return t * t * (3 - 2 * t)
    }

    private static func sky(_ rd: V3, lights: Bool) -> V3 {
        var c = V3.zero
        let gx = atan2(rd.z, rd.x) * 40, gy = rd.y * 46
        let cx = gx.rounded(.down), cy = gy.rounded(.down)
        let r = hash(cx, cy)
        if r > 0.86 && rd.y > -0.05 {
            let at = (V2(hash(cx + 7.1, cy + 7.1), hash(cx + 3.7, cy + 3.7)) - 0.5) * 0.6
            let f = V2(gx - cx, gy - cy) - 0.5
            c += step(0.075 * r, 0, simd_length(f - at)) * (0.25 + 0.75 * hash(cx + 1.3, cy + 1.3))
        }
        guard lights else { return c }
        if rd.y > 0 {
            let q = rd / max(rd.y, 0.001)
            c += 2.3 * step(0.75, 0.45, Swift.abs(q.x - 0.5)) * step(1.1, 0.7, Swift.abs(q.z + 0.4))
            c += 0.9 * step(0.16, 0.08, Swift.abs(q.x + 1.7)) * step(2.6, 1.8, Swift.abs(q.z))
        }
        c += V3(1, 0.72, 0.2) * (0.55 * step(0.22, 0, Swift.abs(rd.y - 0.12)) * step(0.2, 1, rd.z))
        return c + 0.16 * step(-0.1, 0.9, rd.y)
    }

    private static func traces(_ p: V3, _ time: Float) -> V3 {
        let q = fold(p)
        let grow = 1 + max(q.x - 2.15, 0) * 0.34
        let u = q.z / grow
        let lane = simd_clamp((u / pitch - 0.5).rounded(), 0, 5)
        let d = Swift.abs(u - (lane + 0.5) * pitch) * grow
        let alongX = Swift.abs(p.x) > Swift.abs(p.z)
        let side: Float = alongX ? (p.x > 0 ? 0 : 1) : (p.z > 0 ? 2 : 3)
        let half: Float = (alongX ? p.z : p.x) > 0 ? 0 : 1
        let seed = hash(lane + half * 6, side)
        let end = 4.2 + 3.2 * seed
        let on = step(0.022, 0.012, d) * step(1.98, 2.04, q.x) * step(end, end - 0.02, q.x)
        let dot = step(0.075, 0.062, simd_length(V2(q.x - end, d)))
        guard on > 0 || dot > 0 else { return .zero }
        let pulse = pow(fract(q.x * 0.17 - time * (0.25 + 0.2 * seed) + seed), 14)
        return gold * (max(on, dot) * 0.16 + on * pulse * 2.6)
    }

    private static func paint(_ ro: V3, _ rd: V3, _ hit: Hit, _ time: Float) -> Surface {
        let p = ro + rd * hit.distance
        let n = hit.thing == 0 ? V3(0, 1, 0) : normal(p)
        var sun = max(simd_dot(n, key), 0)
        if sun > 0 { sun *= shadow(p + n * 0.004) }
        let ao = occlusion(p, n)
        let face = pow(1 - max(simd_dot(n, -rd), 0), 5)
        var color = V3.zero, mirror = V3.zero
        switch hit.thing {
        case 0:
            let middle = simd_length(V2(p.x, p.z))
            color = V3(repeating: 0.0035 * (sun * 1.2 + 0.4) * ao) + traces(p, time) * (0.4 + 0.6 * ao)
            color += gold * (0.022 * exp(-1.1 * max(middle - 1.5, 0)) * ao)
            mirror = V3(repeating: 0.10 + 0.75 * face)
        case 1:
            color = V3(repeating: 0.020 * (sun * 1.6 + 0.35 * ao))
            mirror = V3(repeating: (0.05 + 0.5 * face) * ao)
        case 2:
            let up: Float = n.y >= 0.5 ? 1 : 0
            let glow = exp(-7 * max(star(p.x, p.z), 0)) * up
            let rim = step(0.012, 0.004, Swift.abs(max(Swift.abs(p.x), Swift.abs(p.z)) - 0.92)) * up
            color = V3(repeating: 0.028 * (sun * 1.5 + 0.35 * ao)) + gold * (0.30 * glow + 0.35 * rim)
            mirror = V3(repeating: (0.16 + 0.6 * face) * ao)
        case 3:
            color = gold * (0.10 * (sun * 1.6 + 0.3 * ao))
            mirror = gold * ((0.85 + 0.15 * face) * (0.35 + 0.65 * ao))
        default:
            color = V3(1.0, 0.56, 0.035) * (0.95 + 0.35 * sun)
            mirror = gold * 0.12
        }
        return Surface(point: p, normal: n, color: color, mirror: mirror)
    }

    private static func trace(_ ro: V3, _ rd: V3, _ time: Float) -> V3 {
        guard let hit = march(ro, rd, steps: 110, far: 16) else { return sky(rd, lights: false) }
        let first = paint(ro, rd, hit, time)
        var color = first.color

        let r = simd_reflect(rd, first.normal)
        let from = first.point + first.normal * 0.006
        if let next = march(from, r, steps: 48, far: 7) {
            let second = paint(from, r, next, time)
            color += first.mirror * (second.color + second.mirror * sky(simd_reflect(r, second.normal), lights: true) * 0.6)
        } else {
            color += first.mirror * (hit.thing == 0 ? sky(r, lights: false) + 0.03 * r.y : sky(r, lights: true))
        }
        let fog = exp(-0.012 * hit.distance * hit.distance)
        return simd_mix(sky(rd, lights: false), color, V3(repeating: fog))
    }

    struct Camera {
        var eye: V3
        var forward: V3
        var right: V3
        var up: V3

        init(angle: Float) {
            eye = V3(cos(angle) * 5.6, 2.55 + 0.75 * sin(angle * 2 + 0.6), sin(angle) * 5.6)
            forward = simd_normalize(V3(0, 0.22, 0) - eye)
            right = simd_normalize(simd_cross(forward, V3(0, 1, 0)))
            up = simd_cross(right, forward)
        }
    }

    // one light ray through the picture at (x, y), -1...1 with y up. `lens` moves the
    // ray inside the lens, so many of them together blur what's out of focus
    static func sample(_ camera: Camera, x: Float, y: Float, aspect: Float, lens: V2, time: Float) -> V3 {
        let rd = simd_normalize(camera.forward * 2.5 + camera.right * (x * aspect) + camera.up * y)
        let offset = camera.right * lens.x + camera.up * lens.y
        let focus: Float = 5.7 // the star
        let target = rd * (focus / simd_dot(rd, camera.forward))
        return trace(camera.eye + offset, simd_normalize(target - offset), time)
    }

    // light to screen color
    @inline(__always)
    static func finish(_ light: V3, x: Float, y: Float) -> V3 {
        let c = light * (2.51 * light + 0.03) / (light * (2.43 * light + 0.59) + 0.14)
        let s = simd_clamp(c, .zero, .one)
        return V3(pow(s.x, 1 / 2.2), pow(s.y, 1 / 2.2), pow(s.z, 1 / 2.2)) * (1 - 0.175 * (x * x + y * y))
    }
}
