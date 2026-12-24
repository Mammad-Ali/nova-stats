// the benchmark's 3d chip for the gpu, the same scene ChipScene draws on the cpu.
// it's all math, no models: every pixel walks a ray through the scene.
// compiled at launch, so the project builds without the metal toolchain
enum ChipShader {
    static let source = """
    #include <metal_stdlib>
    using namespace metal;

    struct View { float2 size; float time; float angle; };

    static float box(float3 p, float3 b, float r) {
        float3 q = abs(p) - b + r;
        return length(max(q, 0.0)) + min(max(q.x, max(q.y, q.z)), 0.0) - r;
    }

    // nova's star: four long points, four short ones. roughly the distance to its edge
    static float star(float2 p) {
        p = abs(p);
        if (p.y > p.x) p = p.yx;
        const float2 tip = float2(0.70, 0), inner = float2(0.111, 0.046), side = float2(0.205, 0.205);
        bool first = p.y * inner.x < p.x * inner.y;
        float2 a = first ? tip : inner, b = first ? inner : side;
        float2 n = normalize(float2(b.y - a.y, a.x - b.x));
        return dot(p - a, n);
    }

    // folds all four sides of the chip onto one: x points away from it, z along its edge
    static float3 fold(float3 p) {
        float2 q = abs(p.xz);
        return q.y > q.x ? float3(q.y, p.y, q.x) : float3(q.x, p.y, q.y);
    }

    constant float pitch = 0.23;

    // distance to the nearest thing, and what it's made of
    static float2 map(float3 p) {
        float2 best = float2(p.y, 0);
        float around = box(p - float3(0, 0.3, 0), float3(2.1, 0.34, 2.1), 0.0);
        if (around > 0.4) return float2(min(best.x, around), best.x < around ? 0.0 : 1.0);

        float d = box(p - float3(0, 0.33, 0), float3(1.5, 0.17, 1.5), 0.05);
        if (d < best.x) best = float2(d, 1);
        d = box(p - float3(0, 0.52, 0), float3(1.06, 0.06, 1.06), 0.035);
        if (d < best.x) best = float2(d, 2);
        d = max(star(p.xz), abs(p.y - 0.59) - 0.022);
        if (d < best.x) best = float2(d, 4);

        float3 q = fold(p);
        q.z -= (clamp(round(q.z / pitch - 0.5), 0.0, 5.0) + 0.5) * pitch;
        d = box(q - float3(1.60, 0.33, 0), float3(0.17, 0.028, 0.066), 0.018);
        d = min(d, box(q - float3(1.755, 0.19, 0), float3(0.030, 0.165, 0.066), 0.018));
        d = min(d, box(q - float3(1.88, 0.036, 0), float3(0.15, 0.030, 0.066), 0.018));
        if (d < best.x) best = float2(d, 3);
        return best;
    }

    static float2 march(float3 ro, float3 rd, int steps, float far) {
        float t = 0.02;
        for (int i = 0; i < steps; i++) {
            float2 h = map(ro + rd * t);
            if (h.x < 0.0007 * t + 0.0002) return float2(t, h.y);
            t += h.x * 0.92;
            if (t > far) break;
        }
        return float2(-1, 0);
    }

    static float3 normalAt(float3 p) {
        const float2 e = float2(0.0012, -0.0012);
        return normalize(e.xyy * map(p + e.xyy).x + e.yyx * map(p + e.yyx).x +
                         e.yxy * map(p + e.yxy).x + e.xxx * map(p + e.xxx).x);
    }

    static float shadow(float3 ro, float3 rd) {
        float light = 1, t = 0.03;
        for (int i = 0; i < 28; i++) {
            float h = map(ro + rd * t).x;
            light = min(light, 9 * h / t);
            if (light < 0.01) break;
            t += clamp(h, 0.02, 0.25);
            if (t > 4) break;
        }
        return clamp(light, 0.0, 1.0);
    }

    static float occlusion(float3 p, float3 n) {
        float sum = 0, weight = 1;
        for (int i = 1; i <= 4; i++) {
            float h = 0.07 * float(i);
            sum += (h - map(p + n * h).x) * weight;
            weight *= 0.7;
        }
        return clamp(1 - 2.2 * sum, 0.0, 1.0);
    }

    static float hash(float2 p) {
        float3 q = fract(float3(p.xyx) * 0.1031);
        q += dot(q, q.yzx + 33.33);
        return fract((q.x + q.y) * q.z);
    }

    // black space with stars, and the studio lights that make metal look like metal
    static float3 sky(float3 rd, bool lights) {
        float3 c = float3(0);
        float2 g = float2(atan2(rd.z, rd.x) * 40, rd.y * 46);
        float2 cell = floor(g), f = fract(g) - 0.5;
        float r = hash(cell);
        if (r > 0.86 && rd.y > -0.05) {
            float2 at = (float2(hash(cell + 7.1), hash(cell + 3.7)) - 0.5) * 0.6;
            c += smoothstep(0.075 * r, 0.0, length(f - at)) * (0.25 + 0.75 * hash(cell + 1.3));
        }
        if (!lights) return c;
        // a big soft light overhead, a long strip on each side, a warm one low behind
        float3 q = rd / max(rd.y, 0.001);
        if (rd.y > 0) {
            c += 2.3 * smoothstep(0.75, 0.45, abs(q.x - 0.5)) * smoothstep(1.1, 0.7, abs(q.z + 0.4));
            c += 0.9 * smoothstep(0.16, 0.08, abs(q.x + 1.7)) * smoothstep(2.6, 1.8, abs(q.z));
        }
        c += float3(1, 0.72, 0.2) * 0.55 * smoothstep(0.22, 0.0, abs(rd.y - 0.12)) * smoothstep(0.2, 1.0, rd.z);
        c += 0.16 * smoothstep(-0.1, 0.9, rd.y);
        return c;
    }

    constant float3 gold = float3(1.0, 0.70, 0.16);
    constant float3 key = float3(0.424, 0.848, -0.318);

    // gold lines on the board, with light running along them
    static float3 traces(float3 p, float time) {
        float3 q = fold(p);
        float grow = 1 + max(q.x - 2.15, 0.0) * 0.34;
        float u = q.z / grow;
        float lane = clamp(round(u / pitch - 0.5), 0.0, 5.0);
        float d = abs(u - (lane + 0.5) * pitch) * grow;
        float side = abs(p.x) > abs(p.z) ? (p.x > 0 ? 0.0 : 1.0) : (p.z > 0 ? 2.0 : 3.0);
        float half_ = (side < 2 ? p.z : p.x) > 0 ? 0.0 : 1.0;
        float seed = hash(float2(lane + half_ * 6, side));
        float end = 4.2 + 3.2 * seed;
        float on = smoothstep(0.022, 0.012, d) * smoothstep(1.98, 2.04, q.x) * smoothstep(end, end - 0.02, q.x);
        float dot_ = smoothstep(0.075, 0.062, length(float2(q.x - end, d))) ;
        float run = fract(q.x * 0.17 - time * (0.25 + 0.2 * seed) + seed);
        float pulse = pow(run, 14.0);
        return gold * (max(on, dot_) * 0.16 + on * pulse * 2.6);
    }

    static float3 paint(float3 ro, float3 rd, float2 hit, float time, thread float3 &bounce, thread float3 &nrm, thread float3 &at) {
        float3 p = ro + rd * hit.x;
        float3 n = hit.y < 0.5 ? float3(0, 1, 0) : normalAt(p);
        float sun = max(dot(n, key), 0.0);
        if (sun > 0) sun *= shadow(p + n * 0.004, key);
        float ao = occlusion(p, n);
        float face = pow(1 - max(dot(n, -rd), 0.0), 5.0);
        float3 color = 0;
        at = p; nrm = n;
        if (hit.y < 0.5) {
            color = float3(0.0035) * (sun * 1.2 + 0.4) * ao + traces(p, time) * (0.4 + 0.6 * ao);
            // the star's light on the board
            color += gold * 0.022 * exp(-1.1 * max(length(p.xz) - 1.5, 0.0)) * ao;
            bounce = float3(0.10 + 0.75 * face);
        } else if (hit.y < 1.5) {
            color = float3(0.020) * (sun * 1.6 + 0.35 * ao);
            bounce = float3(0.05 + 0.5 * face) * ao;
        } else if (hit.y < 2.5) {
            float glow = exp(-7.0 * max(star(p.xz), 0.0)) * step(0.5, n.y);
            float rim = smoothstep(0.012, 0.004, abs(max(abs(p.x), abs(p.z)) - 0.92)) * step(0.5, n.y);
            color = float3(0.028) * (sun * 1.5 + 0.35 * ao) + gold * (0.30 * glow + 0.35 * rim);
            bounce = float3(0.16 + 0.6 * face) * ao;
        } else if (hit.y < 3.5) {
            color = gold * 0.10 * (sun * 1.6 + 0.3 * ao);
            bounce = gold * (0.85 + 0.15 * face) * (0.35 + 0.65 * ao);
        } else {
            color = float3(1.0, 0.56, 0.035) * (0.95 + 0.35 * sun);
            bounce = gold * 0.12;
        }
        return color;
    }

    static float3 render(float3 ro, float3 rd, float time) {
        float2 hit = march(ro, rd, 110, 16);
        if (hit.x < 0) return sky(rd, false);
        float3 bounce, n, p;
        float3 color = paint(ro, rd, hit, time, bounce, n, p);
        float fog = exp(-0.012 * hit.x * hit.x);

        // one mirror bounce
        float3 r = reflect(rd, n);
        float3 from = p + n * 0.006;
        float2 second = march(from, r, 48, 7);
        if (second.x < 0) {
            color += bounce * (hit.y < 0.5 ? sky(r, false) + 0.03 * r.y : sky(r, true));
        } else {
            float3 b2, n2, p2;
            color += bounce * (paint(from, r, second, time, b2, n2, p2) + b2 * sky(reflect(r, n2), true) * 0.6);
        }
        return mix(sky(rd, false), color, fog);
    }

    static float3 finish(float3 c, float2 uv) {
        c = c * (2.51 * c + 0.03) / (c * (2.43 * c + 0.59) + 0.14);
        c = pow(clamp(c, 0.0, 1.0), 1 / 2.2);
        return c * (1 - 0.35 * dot(uv, uv) * 0.5);
    }

    struct Out { float4 position [[position]]; float2 uv; };

    vertex Out scene_vertex(uint id [[vertex_id]]) {
        float2 p = float2((id << 1) & 2, id & 2) * 2 - 1;
        return { float4(p, 0, 1), p };
    }

    fragment float4 scene_fragment(Out in [[stage_in]], constant View &v [[buffer(0)]]) {
        float2 uv = in.uv * float2(v.size.x / v.size.y, 1);
        float a = v.angle;
        float3 ro = float3(cos(a) * 5.6, 2.55 + 0.75 * sin(a * 2 + 0.6), sin(a) * 5.6);
        float3 f = normalize(float3(0, 0.22, 0) - ro);
        float3 s = normalize(cross(f, float3(0, 1, 0)));
        float3 u = cross(s, f);
        float3 rd = normalize(f * 2.5 + s * uv.x + u * uv.y);
        return float4(finish(render(ro, rd, v.time), in.uv), 1);
    }
    """
}
