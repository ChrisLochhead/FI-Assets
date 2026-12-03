// Ground round tiers, part 1: streaks and muzzle flashes (2026-12-02, Rendering/Vfx/GroundShotTiers.cs).
// Kept apart from Explosion.fx (the ship fireballs stay untouched) and from GroundRoundImpacts.fx: the MGFX
// parser falls over on effect files past about 16K characters.
//
// Pixel-shader only: SpriteBatch positions the quad, the batch texture is TilingNoise on LinearWrap. One
// technique per pass and tier (Standard, Cobalt, Blight, Sanguine), so the tier never rides in the colour.
// Vertex colour: R = heavy (0 rifle round, 1 tank / artillery shell), G = seed, B = age 0..1 (muzzle) or
// flow phase 0..1 (streak), A = alpha. Premultiplied for AlphaBlend: light is additive (low alpha), Blight's
// goo and Sanguine's dark core and smoke carry alpha so they read as matter.

#if OPENGL
    #define SV_POSITION POSITION
    #define VS_SHADERMODEL vs_3_0
    #define PS_SHADERMODEL ps_3_0
#else
    #define VS_SHADERMODEL vs_4_0_level_9_3
    #define PS_SHADERMODEL ps_4_0_level_9_3
#endif

Texture2D SpriteTexture;
sampler2D NoiseSampler = sampler_state
{
    Texture = <SpriteTexture>;
};

struct PSInput
{
    float4 Position : SV_POSITION;
    float4 Color    : COLOR0;
    float2 TexCoord : TEXCOORD0;
};

// The fire ramp of Explosion.fx (white -> yellow -> orange -> deep red by heat).
float3 Ramp(float h)
{
    float3 lo = lerp(float3(0.55, 0.08, 0.02), float3(1.0, 0.42, 0.08), saturate(h / 0.35));
    float3 mid = lerp(float3(1.0, 0.42, 0.08), float3(1.0, 0.80, 0.32), saturate((h - 0.35) / 0.35));
    float3 hi = lerp(float3(1.0, 0.80, 0.32), float3(1.0, 0.97, 0.88), saturate((h - 0.7) / 0.3));
    return h < 0.35 ? lo : (h < 0.7 ? mid : hi);
}

float3 Ramp4(float h, float3 c0, float3 c1, float3 c2, float3 c3)
{
    float3 lo = lerp(c0, c1, saturate(h / 0.35));
    float3 mid = lerp(c1, c2, saturate((h - 0.35) / 0.35));
    float3 hi = lerp(c2, c3, saturate((h - 0.7) / 0.3));
    return h < 0.35 ? lo : (h < 0.7 ? mid : hi);
}

float Gauss(float v, float w) { float k = v / w; return exp(-k * k); }

static const float RH = 0.90;            // TUNE: streak head position along the quad (GroundShotFx.TracerHeadShare)
static const float MuzzleOrigin = 0.2;   // TUNE: share of the quad behind the muzzle (GroundShotFx.MuzzleOriginShare)
static const float MuzzleCore = 38.0;    // TUNE: tightness of the white core
static const float MuzzleCone = 0.55;    // TUNE: how wide the forward plume opens

// Streak frame: trail fade toward the tail, the hot head and the cut-off past it.
void StreakFrame(float u, float headW, float fade, out float along, out float head, out float tip)
{
    along = pow(saturate(u / RH), fade);
    head = Gauss(u - RH, headW);
    tip = 1.0 - smoothstep(RH, 1.0, u);
}

// Standard: a hot amber-white tracer, soft glow, a short ember trail that flickers.
float4 RoundStreakStandardPS(PSInput input) : COLOR0
{
    float u = input.TexCoord.x, y = (input.TexCoord.y - 0.5) * 2.0;
    float seed = input.Color.g, ph = input.Color.b;
    float along, head, tip;
    StreakFrame(u, 0.055, 1.7, along, head, tip);
    float core = Gauss(y, 0.14);
    float glow = Gauss(y, 0.42) * 0.5;
    float fl = 0.8 + 0.4 * tex2D(NoiseSampler, float2(u * 0.3 - ph * 3.0, seed)).b;
    float body = (core * 1.15 + glow) * along * tip * fl;
    float hot = head * (core * 2.0 + glow * 2.2 + Gauss(y, 0.3) * 0.6);
    float3 trail = lerp(float3(1.0, 0.32, 0.06), float3(1.0, 0.78, 0.42), along);
    float3 rgb = trail * body + float3(1.0, 0.94, 0.80) * hot;
    return float4(rgb * 1.3, saturate(core * along * tip) * 0.12) * input.Color.a;
}

// Cobalt: a thick charged bolt, electric blue glow and crackling arcs that flicker along the path.
float4 RoundStreakCobaltPS(PSInput input) : COLOR0
{
    float u = input.TexCoord.x, y = (input.TexCoord.y - 0.5) * 2.0;
    float seed = input.Color.g, ph = input.Color.b;
    float along, head, tip;
    StreakFrame(u, 0.07, 1.2, along, head, tip);
    float core = Gauss(y, 0.17);
    float glow = Gauss(y, 0.5) * 0.6;
    float jag = tex2D(NoiseSampler, float2(u * 0.32 + seed, ph * 2.3)).b;
    float wav = tex2D(NoiseSampler, float2(u * 0.18 - ph * 0.9, seed * 1.7)).r;
    float ay = (wav - 0.5) * 2.2 + (jag - 0.5) * 0.7;
    float gate = smoothstep(0.42, 0.62, tex2D(NoiseSampler, float2(u * 0.22 - ph * 2.0, seed + 0.41)).g);
    float arc = Gauss(y - ay, 0.075) * gate * pow(saturate(u / RH), 0.6) * tip;
    float body = (core * 1.3 + glow) * along * tip;
    float hot = head * (core * 2.4 + glow * 2.0 + Gauss(y, 0.45) * 0.9);
    float3 deep = float3(0.10, 0.28, 1.0), elec = float3(0.35, 0.68, 1.0), white = float3(0.88, 0.96, 1.0);
    float3 rgb = lerp(deep, elec, along) * glow * along * tip * 1.4 + white * core * along * tip * 1.2
               + elec * arc * 1.6 + white * arc * 0.5 + white * hot;
    return float4(rgb * 1.3, saturate(core * along * tip) * 0.15) * input.Color.a;
}

// Blight: a viscous glowing bolt, lumpy along its length, dark goo inside a bright lime skin.
float4 RoundStreakBlightPS(PSInput input) : COLOR0
{
    float u = input.TexCoord.x, y = (input.TexCoord.y - 0.5) * 2.0;
    float seed = input.Color.g, ph = input.Color.b;
    float along, head, tip;
    StreakFrame(u, 0.08, 1.1, along, head, tip);
    float lump = tex2D(NoiseSampler, float2(u * 0.55 - ph * 1.6, seed)).b;
    float w = (0.16 + 0.16 * lump) * (0.45 + 0.55 * along) + Gauss(u - RH, 0.06) * 0.18;
    float ay = (tex2D(NoiseSampler, float2(u * 0.2 + seed, ph * 0.5)).r - 0.5) * 0.25 * (1.0 - along);
    float yy = y - ay;
    float inside = smoothstep(w, w * 0.55, abs(yy)) * tip * smoothstep(0.0, 0.12, u);
    float skin = Gauss(abs(yy) - w * 0.72, w * 0.28) * tip * smoothstep(0.0, 0.12, u);
    float glow = Gauss(yy, w * 2.6) * 0.45 * along * tip;
    float hot = head * Gauss(yy, w * 0.9);
    float3 goo = float3(0.10, 0.38, 0.04), lime = float3(0.55, 1.0, 0.18), pale = float3(0.86, 1.0, 0.55);
    float3 rgb = goo * inside * 0.9 + lime * skin * (0.7 + 0.6 * along) + lime * glow + pale * hot * 1.6;
    float a = saturate(inside * 0.72 * (0.5 + 0.5 * along));
    return float4(rgb, a) * input.Color.a;
}

// Sanguine: a dark crimson core inside a red-hot edge, a white-hot head in a red corona and a smoky
// crimson trail that boils behind it.
float4 RoundStreakSanguinePS(PSInput input) : COLOR0
{
    float u = input.TexCoord.x, y = (input.TexCoord.y - 0.5) * 2.0;
    float seed = input.Color.g, ph = input.Color.b;
    float along, head, tip;
    StreakFrame(u, 0.075, 1.0, along, head, tip);
    float w = 0.2 * (0.55 + 0.45 * along);
    float coreM = Gauss(y, w) * along * tip;
    float rim = Gauss(abs(y) - w * 1.05, 0.07 + 0.03 * along) * along * tip;
    float n = tex2D(NoiseSampler, float2(u * 0.5 - ph * 1.4, y * 0.25 + seed)).r;
    float n2 = tex2D(NoiseSampler, float2(u * 1.1 - ph * 2.6, y * 0.6 + seed * 2.0)).b;
    float spread = 0.25 + 0.6 * (1.0 - u);
    float smoke = Gauss(y, spread) * smoothstep(0.35, 0.7, n * 0.7 + n2 * 0.45) * smoothstep(0.0, 0.25, u) * (1.0 - smoothstep(0.55, 0.92, u));
    float glow = Gauss(y, 0.55) * 0.5 * along * tip;
    float hot = head * (Gauss(y, 0.2) * 2.6 + Gauss(y, 0.6) * 1.2);
    float3 crimson = float3(0.42, 0.0, 0.03), red = float3(1.0, 0.12, 0.06), hotc = float3(1.0, 0.86, 0.78);
    float coreA = coreM * 0.85;
    float smokeA = smoke * 0.55 * (1.0 - coreA);
    float3 rgb = crimson * coreA * 0.6 + red * rim * 1.7 + red * glow * 0.9 + float3(0.22, 0.01, 0.02) * smokeA
               + lerp(red, hotc, 0.65) * hot;
    return float4(rgb, saturate(coreA + smokeA)) * input.Color.a;
}

// -- Round muzzle flashes. Quad x runs along the barrel (muzzle at MuzzleOrigin), y across. --

void MuzzleShape(float2 tc, float age, float seed, float heavy, out float x, out float y, out float xs, out float core, out float plume, out float side)
{
    x = (tc.x - MuzzleOrigin) / (1.0 - MuzzleOrigin);
    y = (tc.y - 0.5) * 2.0;
    float reach = lerp(0.5, 1.0, smoothstep(0.0, 0.3, age));
    xs = x / reach;
    core = exp(-(x * x * MuzzleCore + y * y * MuzzleCore * 0.8));
    float w = 0.10 + MuzzleCone * (0.75 + 0.45 * heavy) * saturate(xs);
    plume = exp(-(y / w) * (y / w) * 2.0) * pow(saturate(1.0 - xs), 1.3) * step(0.0, x);
    float n = tex2D(NoiseSampler, float2(xs * 0.9 + seed, y * 0.35 + seed * 3.1)).r;
    float n2 = tex2D(NoiseSampler, float2(xs * 2.3 - seed * 1.7, y * 0.9 + 0.37)).g;
    plume *= 0.45 + 1.1 * n * (0.7 + 0.6 * n2);
    side = heavy * exp(-x * x * 70.0) * exp(-abs(y) * 2.2) * smoothstep(0.05, 0.35, abs(y)) * 0.6;
}

// A four-point star at the muzzle: the punch of the shot.
float MuzzleStar(float x, float y, float age)
{
    float s = exp(-abs(y) * 26.0) * exp(-abs(x) * 3.5) + exp(-abs(x) * 30.0) * exp(-abs(y) * 4.5) * 0.7;
    return s * saturate(1.0 - age * 2.2);
}

float MuzzleEdge(float2 tc, float y)
{
    return (1.0 - smoothstep(0.85, 1.0, abs(y))) * (1.0 - smoothstep(0.92, 1.0, tc.x)) * smoothstep(0.0, 0.06, tc.x);
}

float4 RoundMuzzleStandardPS(PSInput input) : COLOR0
{
    float age = input.Color.b, seed = input.Color.g, heavy = step(0.5, input.Color.r);
    float x, y, xs, core, plume, side;
    MuzzleShape(input.TexCoord, age, seed, heavy, x, y, xs, core, plume, side);
    float inv = 1.0 - age;
    float e = (core * 2.0 + plume * 1.15 + side + MuzzleStar(x, y, age) * 1.2) * inv * inv * MuzzleEdge(input.TexCoord, y);
    float3 rgb = Ramp(saturate(e * 0.85 + core * 0.5)) * e;
    return float4(rgb * 1.15, saturate(e) * 0.12) * input.Color.a;
}

float4 RoundMuzzleCobaltPS(PSInput input) : COLOR0
{
    float age = input.Color.b, seed = input.Color.g, heavy = step(0.5, input.Color.r);
    float x, y, xs, core, plume, side;
    MuzzleShape(input.TexCoord, age, seed, heavy, x, y, xs, core, plume, side);
    float inv = 1.0 - age;
    float j = tex2D(NoiseSampler, float2(x * 0.45 + seed, age * 0.6 + 0.2)).b;
    float m = tex2D(NoiseSampler, float2(x * 0.15 - seed, seed * 2.3)).r;
    float fy = ((m - 0.5) * 2.4 + (j - 0.5) * 0.8) * saturate(x * 1.4);
    float fork = Gauss(y - fy, 0.05) * step(0.0, x) * (1.0 - smoothstep(0.4, 1.0, xs));
    float fy2 = -fy * 0.8 + (j - 0.5) * 0.5;
    fork += Gauss(y - fy2, 0.04) * step(0.0, x) * (1.0 - smoothstep(0.2, 0.75, xs)) * 0.7;
    float e = (core * 2.2 + plume * 1.0 + side + MuzzleStar(x, y, age) * 1.4 + fork * 1.3) * inv * inv * MuzzleEdge(input.TexCoord, y);
    float3 rgb = Ramp4(saturate(e * 0.75 + core * 0.5), float3(0.06, 0.16, 0.7), float3(0.18, 0.45, 1.0), float3(0.55, 0.8, 1.0), float3(0.92, 0.97, 1.0)) * e;
    return float4(rgb * 1.25, saturate(e) * 0.12) * input.Color.a;
}

float4 RoundMuzzleBlightPS(PSInput input) : COLOR0
{
    float age = input.Color.b, seed = input.Color.g, heavy = step(0.5, input.Color.r);
    float x, y, xs, core, plume, side;
    MuzzleShape(input.TexCoord, age, seed, heavy, x, y, xs, core, plume, side);
    float inv = 1.0 - age;
    float blob = tex2D(NoiseSampler, float2(xs * 0.35 + seed, y * 0.3 - seed)).b;
    float goo = smoothstep(0.35, 0.55, plume * (0.6 + blob)) * step(0.0, x);
    float e = (core * 1.8 + plume * 0.8 + side + MuzzleStar(x, y, age) * 0.9 + goo * 0.5) * inv * inv * MuzzleEdge(input.TexCoord, y);
    float3 rgb = Ramp4(saturate(e * 0.8 + core * 0.5), float3(0.08, 0.3, 0.02), float3(0.3, 0.8, 0.08), float3(0.7, 1.0, 0.3), float3(0.95, 1.0, 0.8)) * e;
    float a = saturate(goo * inv * 0.55 * MuzzleEdge(input.TexCoord, y)) + saturate(e) * 0.1;
    return float4(rgb + float3(0.04, 0.16, 0.02) * goo * inv * 0.6, saturate(a)) * input.Color.a;
}

float4 RoundMuzzleSanguinePS(PSInput input) : COLOR0
{
    float age = input.Color.b, seed = input.Color.g, heavy = step(0.5, input.Color.r);
    float x, y, xs, core, plume, side;
    MuzzleShape(input.TexCoord, age, seed, heavy, x, y, xs, core, plume, side);
    float inv = 1.0 - age;
    // A crimson shock disc bursting from the muzzle point (in quad space the muzzle sits at x = 0).
    float2 q = float2(x * 1.6, y);
    float d = length(q);
    float rr = lerp(0.05, 0.7, 1.0 - inv * inv);
    float ring = Gauss(d - rr, 0.05 + 0.05 * age) * inv * 1.1;
    float e = (core * 2.4 + plume * 1.3 + side * 1.2 + MuzzleStar(x, y, age) * 1.6) * inv * inv;
    float dark = smoothstep(0.25, 0.9, plume) * 0.6 * inv;
    float edge = MuzzleEdge(input.TexCoord, y);
    float h = saturate(e * 0.7 + core * 0.6);
    float3 rgb = Ramp4(h, float3(0.3, 0.0, 0.02), float3(0.85, 0.05, 0.05), float3(1.0, 0.35, 0.25), float3(1.0, 0.9, 0.85)) * e
               + float3(1.0, 0.1, 0.08) * ring;
    float a = saturate(dark * (1.0 - saturate(e)) + saturate(e) * 0.12) * edge;
    return float4(rgb * edge * 1.2, a) * input.Color.a;
}


technique RoundStreakStandard
{
    pass P0
    {
        PixelShader = compile PS_SHADERMODEL RoundStreakStandardPS();
    }
}

technique RoundStreakCobalt
{
    pass P0
    {
        PixelShader = compile PS_SHADERMODEL RoundStreakCobaltPS();
    }
}

technique RoundStreakBlight
{
    pass P0
    {
        PixelShader = compile PS_SHADERMODEL RoundStreakBlightPS();
    }
}

technique RoundStreakSanguine
{
    pass P0
    {
        PixelShader = compile PS_SHADERMODEL RoundStreakSanguinePS();
    }
}

technique RoundMuzzleStandard
{
    pass P0
    {
        PixelShader = compile PS_SHADERMODEL RoundMuzzleStandardPS();
    }
}

technique RoundMuzzleCobalt
{
    pass P0
    {
        PixelShader = compile PS_SHADERMODEL RoundMuzzleCobaltPS();
    }
}

technique RoundMuzzleBlight
{
    pass P0
    {
        PixelShader = compile PS_SHADERMODEL RoundMuzzleBlightPS();
    }
}

technique RoundMuzzleSanguine
{
    pass P0
    {
        PixelShader = compile PS_SHADERMODEL RoundMuzzleSanguinePS();
    }
}
