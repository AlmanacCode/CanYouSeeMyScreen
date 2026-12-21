// Coordinates, palette and light functions from First Light in design/prototype.
enum FirstLightShader {
    static let source = """
        #include <metal_stdlib>
        using namespace metal;
        float3 rgb(uint n) { return float3(n >> 16, (n >> 8) & 255, n & 255) / 255.; }
        float3 tint(uint a, uint b, float t) { return mix(rgb(a), rgb(b), t); }
        float glow(float2 p, float2 c, float2 radius, float fall = .28) {
            float r = length((p - c) / radius);
            return r < .37 ? mix(1.f, fall, r / .37) : fall * saturate((1 - r) / .63);
        }
        float3 ramp(float3 a, float3 b, float x, float low, float high) {
            return mix(a, b, saturate((x - low) / (high - low)));
        }
        constant float heights[] = {0, .19, .30, .49, .575, .70};
        constant uint colors[][7] = {{0x031021, 0x0a203a, 0x143754, 0x31617b, 0x29526b, 0x061628, 0x18344b},
                                     {0x081b34, 0x103355, 0x25506d, 0xac8c73, 0x496778, 0x0c2539, 0x344e60},
                                     {0x0d2644, 0x1c4568, 0x406780, 0xfbb573, 0x80807a, 0x142f43, 0x5b6870},
                                     {0x184261, 0x436f8b, 0xb89b84, 0xffc16f, 0xcb9d6e, 0x234354, 0x937e6b},
                                     {0x205578, 0x7496a3, 0xe9ad73, 0xffc06b, 0xe7b273, 0x2f5261, 0xbc946d},
                                     {0x37789d, 0x93b7c4, 0xf3ce9f, 0xffdb92, 0xccb592, 0x295568, 0xbba987}};
        // Dimmed choices retain part of the original landscape through the glass.
        kernel void frost(texture2d<float, access::read_write> sky [[texture(0)]],
                          texture2d<float, access::read> blurred [[texture(1)]],
                          constant float4 &rect [[buffer(0)]], constant float2 &style [[buffer(1)]],
                          uint2 p [[thread_position_in_grid]]) {
            uint2 id = uint2(rect.xy) + p;
            float2 halfSize = .5 * rect.zw;
            float2 q = abs(float2(id) + .5 - rect.xy - halfSize) - halfSize + style.x;
            float coverage = saturate(style.x + .5 - length(max(q, 0.)));
            sky.write(mix(sky.read(id), blurred.read(id), coverage * style.y), id);
        }
        kernel void coast(texture2d<uint, access::read> body [[texture(0)]],
                          texture2d<uint, access::read> detail [[texture(1)]],
                          texture2d<float, access::read> paper [[texture(2)]],
                          texture2d<float, access::write> out [[texture(3)]],
                          constant float4 &state [[buffer(0)]], uint2 id [[thread_position_in_grid]]) {
            float2 pos = (float2(id) + .5) * float2(1600, 1000) / float2(out.get_width(), out.get_height());
            float x = pos.x, y = pos.y, p = state.x, t = state.y;
            uint2 uv = uint2(pos);
            uint4 mat = body.read(uv), d = detail.read(uv);
            int i = 1;
            while (i < 5 && p > heights[i])
                i++;
            float3 c[7];
            for (int j = 0; j < 7; j++)
                c[j] =
                    tint(colors[i - 1][j], colors[i][j], (p - heights[i - 1]) / (heights[i] - heights[i - 1]));
            float3 zen = c[0], sky = c[1], air = c[2], rim = c[3], surface = c[4], deep = c[5], haze = c[6],
                   white = float3(1), cream = rgb(0xfff4c7), lamp = rgb(0xffda8d);
            float dawn = smoothstep(.08f, .56f, p), morning = smoothstep(.32f, .8f, p),
                  direct = smoothstep(.524f, .696f, p), stars = 1 - smoothstep(.05f, .46f, p);
            float u = p - .592, sy = 656 - 575 * u - 1396.8 * max(0.f, u) * max(0.f, u),
                  sx = 1374 + (sy - 656) * .326;
            float2 sun(sx, sy), shore(sx, 656);
            float land = smoothstep(.17f, .95f, p), lit = direct;
            float3 ink = tint(0x040f1e, 0x243f49, land), shadow = tint(0x07192b, 0x385866, land),
                   grass = tint(0x071928, 0xa69a53, land), gold = tint(0x253040, 0xe8b76e, lit);
            float3 a;
            if (y < 656) {
                float f = y / 656;
                a = f < .44  ? ramp(zen, sky, f, 0, .44)
                    : f < .8 ? ramp(sky, air, f, .44, .8)
                             : ramp(air, rim, f, .8, 1);
                a = mix(a, rgb(0x86cee8), .1 * stars * glow(pos, float2(1320, 500), float2(1150, 620)));
                a = mix(a, rgb(0x2367a1), .15 * stars * glow(pos, float2(251, 276), float2(530, 570)));
                if (d.w > 0)
                    a = mix(a, d.z < 40 ? cream : white,
                            d.w / 255.f * stars * (.66 + .19 * sin(d.z / 40.f + t * .73)) *
                                (1 - smoothstep(350.f, 617.f, y)) *
                                (.36 + .64 * smoothstep(210.f, 590.f, abs(x - 800))));
                a = mix(a, rgb(0xffa557), .87 * smoothstep(.08f, .4f, p) * glow(pos, shore, float2(692, 257)));
                a = mix(a, lamp, .57 * smoothstep(.23f, .64f, p) * glow(pos, sun, float2(734, 680)));
                a = mix(a, rgb(0xffba52), .8 * smoothstep(.29f, .55f, p) * glow(pos, sun, float2(390, 335)));
                a = mix(a, rgb(0x08203a),
                        .4 * smoothstep(.07f, .29f, p) * (1 - smoothstep(.3f, .48f, p)) *
                            glow(pos, float2(790, 518), float2(728, 294), .67));
                if (y < 580) {
                    uint v = detail.read(uint2((x + 63 - 48 * p) * 1440 / 1690, y * 522 / 580)).x;
                    float3 cloud = rgb(0xfffffb) - float3(64, 45, 31) * float(v % 16) / 3264;
                    float4 mid = float4(mix(air, lamp, dawn * .4), .68);
                    float4 col = y < 290 ? mix(float4(zen, .72 * (1 - morning)), mid, y / 290)
                                         : mix(mid, float4(rim, .83), (y - 290) / 290);
                    a = mix(a, mix(cloud, col.rgb, col.a),
                            float(v / 16) / 15 * (.052 + .16 * smoothstep(.09f, .35f, p) + .61 * morning));
                }
                a = mix(a, lamp, .48 * smoothstep(.4f, .58f, p) * glow(pos, sun, float2(182)));
                a = mix(a, white, .31 * smoothstep(.47f, .59f, p) * glow(pos, sun, float2(95)));
            } else {
                float f = (y - 656) / 344;
                a = mix(surface, deep, f < .23 ? .41 * f / .23 : .41 + .59 * (f - .23) / .77);
            }
            a = mix(a, rgb(0xffe4ab),
                    .42 * smoothstep(.18f, .6f, p) * glow(pos, shore + float2(0, 12), float2(520, 243)));
            if (y >= 656)
                a = mix(a, rgb(mat.z % 2 ? 0xfffefa : 0x061523), float(mat.z / 2) / 63 * (.1 + .60 * land));
            float g = smoothstep(.29f, .62f, p);
            a = mix(a, rgb(0xffe19b), .61 * g * glow(pos, shore, float2(94, 520)));
            if (y >= 656) {
                float r = length((pos - shore) / float2(254, 584));
                a = mix(a, rgb(0xfffbe4),
                        float(mat.w) / 31 * g *
                            (r < .25   ? mix(1.f, .933f, r / .25)
                             : r < .56 ? mix(.933f, .333f, (r - .25) / .31)
                                       : .333 * saturate((1 - r) / .44)));
                if (abs(x - sx) < 150) {
                    uint4 spark = detail.read(uint2(800 + x - sx, y));
                    a = mix(a, white,
                            spark.w / 255.f * smoothstep(.518f, .595f, p) *
                                (.62 + .38 * sin(t * 1.45 + float(spark.z))));
                }
            }
            a = mix(a, cream, .83 * dawn * glow(pos, shore, float2(330, 8)));
            a = mix(a, cream, .28 * dawn * glow(pos, shore, float2(140, 45)));
            switch (mat.x) {
            case 1:
                a = ramp(mix(haze, sky, .35), mix(haze, rim, .16), y, 450, 660);
                break;
            case 2:
                a = ramp(tint(0x10263c, 0x638396, land), haze, y, 553, 684);
                break;
            case 3:
                a = ramp(tint(0x0b2036, 0x4a6775, land), mix(haze, deep, .35), y, 535, 733);
                break;
            case 4:
                a = ramp(mix(haze, deep, .22), haze, y, 614, 680);
                break;
            }
            a = mix(a, rgb(0xffcd87), .48 * dawn * glow(pos, shore, float2(636, 182)));
            a = mix(a, cream, .12 * direct * glow(pos, sun, float2(300)));
            if (y < 656 && distance(pos, sun) < 40)
                a = mix(white, mix(cream, white, morning), (y - sy + 40) / 80);
            if (y >= 522) a = mix(a, mix(surface, rgb(0xffe4ab), .66), float(d.y) / 15 * (.1 + .75 * land));
            float on = max(state.z, 1 - smoothstep(.24f, .53f, p));
            if (x > 209 && x < 434 && y > 416 - (x - 209) * .089 && y < 425 + (x - 209) * .187)
                a = mix(a, lamp, .16 * on * (434 - x) / 225);
            switch (mat.x) {
            case 5:
                a = mix(haze, rgb(0x142c3d), .34 + .58 * (y - 656) / 344);
                if (mat.y == 5)
                    a = mix(a, gold, .61 * lit);
                break;
            case 6:
            case 7:
            case 8:
            case 9:
                a = mat.x <= 7 ? shadow : ink;
                if (mat.y == 1)
                    a = mix(a, ink, .4);
                if (mat.y == 2)
                    a = mix(a, haze, .115);
                if (mat.y == 3)
                    a = mix(a, gold, .23 * lit);
                if (mat.y == 4)
                    a = mix(a, ink, .21);
                break;
            case 10:
                a = tint(0x071524, 0x666e39, land);
                break;
            case 11:
            case 22:
                a = grass;
                break;
            case 12:
                a = tint(0x06111f, 0x314552, land);
                break;
            case 13:
                a = tint(0x1c3749, 0xffefd0, land);
                break;
            case 14:
                a = x < 208 ? ramp(shadow, tint(0x153047, 0x96a4a1, land), x, 183, 208)
                    : x < 218
                        ? ramp(tint(0x153047, 0x96a4a1, land), tint(0x1c3749, 0xffefd0, land), x, 208, 218)
                        : ramp(tint(0x1c3749, 0xffefd0, land), tint(0x203a47, 0xfff4ca, direct), x, 218, 237);
                break;
            case 18:
                a = mix(grass, gold, .92 * lit);
                break;
            case 15:
            case 21:
                a = ink;
                break;
            case 16:
                a = tint(0x1b3542, 0xffcd79, on);
                break;
            case 17:
                a = tint(0xa8d3dc, 0xfff4ae, on);
                break;
            }
            if (y < 522) d.x = d.y;
            if (d.x >= 16) {
                float3 vegetation[] = {ink,
                                       tint(0x041121, 0x203f40, land),
                                       tint(0x0b2032, 0x827f3e, land),
                                       ink,
                                       grass,
                                       tint(0x061223, 0x374e38, land),
                                       gold,
                                       tint(0x040e1b, 0x30442e, land),
                                       tint(0x0d1e28, 0xb69d52, land),
                                       cream};
                float density[] = {1, 1, .73, .63, .63, .63, .49 * lit, .84, .75, .81 * lit};
                uint v = d.x / 16 - 1;
                a = mix(a, vegetation[v], float(d.x % 16) / 15 * density[v]);
            }
            float2 beacon(209, 420);
            a = mix(a, lamp, .53 * on * glow(pos, beacon, float2(91)));
            a = mix(a, lamp, .9 * on * glow(pos, beacon, float2(32)));
            a = mix(a, white, on * glow(pos, beacon, float2(13)));
            a = mix(a, rgb(0x061a32),
                    .65 * smoothstep(.12f, .26f, p) * (1 - smoothstep(.30f, .49f, p)) *
                        glow(pos, float2(825, 650), float2(591, 246), .9));
            float grain = paper.read(uv % 200).x;
            a += min(a, 1 - a) * (.056 * (2 * grain - 1));
            float rise = smoothstep(.28f, .6f, p);
            a = mix(a, float3(dot(a, float3(.213, .715, .072))), .4 * rise) * (1 - .06 * rise);
            if (state.w != 0) {
                bool quiet = state.w < 0;
                float r = length((pos - float2(800, quiet ? 510 : 530)) /
                                 (quiet ? float2(784, 490) : float2(752, 420)));
                a = mix(a, rgb(quiet ? 0x08172c : 0x081729),
                        abs(state.w) *
                            (quiet ? (r < .56 ? mix(.78f, .47f, r / .56) : .47 * saturate((1 - r) / .44))
                                   : .6 * saturate(1 - r)));
            }
            out.write(float4(a, 1), id);
        }
        """
}
