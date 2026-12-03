// Ground round tiers, part 2: impacts (2026-12-02, Rendering/Vfx/GroundShotTiers.cs). Same contract as
// GroundRounds.fx; the quad is centred on the hit. Standard shells keep Explosion.fx's Fireball.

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

static const float Grow0 = 0.30;      // the Fireball's growth, warp, turbulence and dissolve (Explosion.fx)
static const float Grow1 = 0.95;
static const float Warp = 0.18;
static const float Turb = 0.75;
static const float Dissolve = 0.95;

// The Fireball's billowing ball (same warp and dissolve), for tier impacts: heat and emission out.
void FireBody(float2 uv, float age, float seed, out float heat, out float emit, out float n)
{
    float2 p = (uv - 0.5) * 2.0;
    float2 so = float2(seed * 7.31, seed * 3.17);
    float inv = 1.0 - age;
    float radius = lerp(Grow0, Grow1, 1.0 - inv * inv * inv);
    float2 w = tex2D(NoiseSampler, uv * 0.22 + so + float2(0.0, age * 0.05)).rg;
    float2 pw = p + (w - 0.5) * (Warp * 2.0);
    float n1 = tex2D(NoiseSampler, pw * 0.20 + so.yx - float2(0.0, age * 0.06)).b;
    float n2 = tex2D(NoiseSampler, pw * 0.5 + so * float2(1.7, 1.3)).r;
    n = n1 * 0.65 + n2 * 0.35;
    float body = 1.0 - length(pw) / radius + (n - 0.5) * Turb;
    float fire = smoothstep(age * Dissolve - 0.05, age * Dissolve + 0.25, body);
    heat = saturate(body * 1.25 - age * 1.2);
    emit = fire * smoothstep(0.0, 0.3, heat) * pow(max(inv, 0.0001), 0.8);
}

// Radial spikes: ray brightness by angle (noise round the circle), reaching out as the hit grows.
float Spikes(float2 p, float d, float seed, float count, float reach, float thresh)
{
    float ang = atan2(p.y, p.x) * 0.15915494 + 0.5;
    float s = tex2D(NoiseSampler, float2(ang * count + seed * 5.0, seed)).b;
    return smoothstep(thresh, thresh + 0.18, s) * (1.0 - smoothstep(reach * 0.4, reach, d));
}

float ShockRing(float d, float age, float r0, float r1, float w0)
{
    float iu = 1.0 - age;
    float r = lerp(r0, r1, 1.0 - iu * iu * iu);
    return Gauss(d - r, w0 + 0.05 * age) * pow(max(iu, 0.0001), 1.5);
}

// Standard rifle hit: a hot white-amber star with short spark rays.
float4 RoundImpactStandardPS(PSInput input) : COLOR0
{
    float age = input.Color.b, seed = input.Color.g;
    float2 p = (input.TexCoord - 0.5) * 2.0;
    float d = length(p);
    float inv = 1.0 - age;
    float flash = exp(-d * d * 26.0) * inv * inv * 1.6;
    float rays = Spikes(p, d, seed, 9.0, lerp(0.35, 0.9, 1.0 - inv * inv), 0.5) * exp(-d * 1.5) * pow(max(inv, 0.0001), 2.0);
    float star = (exp(-abs(p.y) * 22.0) * exp(-abs(p.x) * 4.0) + exp(-abs(p.x) * 22.0) * exp(-abs(p.y) * 4.0)) * saturate(1.0 - age * 3.0);
    float e = (flash + rays * 0.9 + star) * (1.0 - smoothstep(0.85, 1.0, d));
    return float4(Ramp(saturate(e * 0.8)) * e * 1.2, saturate(e) * 0.1) * input.Color.a;
}

// Cobalt: a blue-white flash, jagged electric spikes, a crisp shock ring; shells add a plasma ball.
float4 RoundImpactCobaltPS(PSInput input) : COLOR0
{
    float age = input.Color.b, seed = input.Color.g, heavy = step(0.5, input.Color.r);
    float2 p = (input.TexCoord - 0.5) * 2.0;
    float d = length(p);
    float inv = 1.0 - age;
    float heat, emit, n;
    FireBody(input.TexCoord, saturate(age * 1.15), seed, heat, emit, n);
    float ball = emit * heavy * 1.2;
    float flash = exp(-d * d * 22.0) * saturate(1.0 - age / 0.3) * 1.8;
    float flick = step(0.35, frac(age * 7.0 + seed));
    float rays = Spikes(p, d, seed, 13.0, lerp(0.4, 0.95, 1.0 - inv * inv), 0.56) * exp(-d * 1.2) * inv * (0.6 + 0.4 * flick);
    float ring = ShockRing(d, age, 0.08, 0.92, 0.03);
    float edge = 1.0 - smoothstep(0.88, 1.0, d);
    float3 cold = float3(0.2, 0.5, 1.0), white = float3(0.88, 0.96, 1.0);
    float3 ballRgb = Ramp4(heat, float3(0.03, 0.08, 0.45), float3(0.12, 0.35, 1.0), float3(0.45, 0.75, 1.0), white) * ball;
    float3 rgb = (ballRgb + white * flash + cold * rays * 1.3 + white * rays * 0.4 + cold * ring * 1.4 + white * ring * 0.5) * edge;
    return float4(rgb * 1.2, saturate((ball + flash) * 0.15)) * input.Color.a;
}

// Blight: a splash of glowing goo that spreads, breaks into globules and leaves a toxic haze.
float4 RoundImpactBlightPS(PSInput input) : COLOR0
{
    float age = input.Color.b, seed = input.Color.g, heavy = step(0.5, input.Color.r);
    float2 p = (input.TexCoord - 0.5) * 2.0;
    float d = length(p);
    float inv = 1.0 - age;
    float2 so = float2(seed * 5.3, seed * 2.9);
    float2 wv = tex2D(NoiseSampler, input.TexCoord * 0.3 + so).rg;
    float2 pw = p + (wv - 0.5) * 0.5;
    float r = lerp(0.18, 0.78, 1.0 - pow(max(inv, 0.0001), 4.0));
    float glob = tex2D(NoiseSampler, pw * 0.35 + so.yx).b;
    float body = 1.0 - length(pw) / r + (glob - 0.5) * 1.1;
    float goo = smoothstep(age * 0.9, age * 0.9 + 0.12, body);
    float skin = goo * (1.0 - smoothstep(age * 0.9 + 0.08, age * 0.9 + 0.3, body));
    float spec = exp(-dot(pw + float2(0.12, 0.16) * r, pw + float2(0.12, 0.16) * r) * 60.0 / (r * r)) * goo;
    float flash = exp(-d * d * 18.0) * saturate(1.0 - age / 0.22) * 1.4;
    float hn = tex2D(NoiseSampler, p * 0.25 + so - float2(0.0, age * 0.1)).r;
    float haze = exp(-d * d * 2.2) * smoothstep(0.1, 0.5, age) * inv * smoothstep(0.35, 0.65, hn) * (0.45 + 0.25 * heavy);
    float edge = 1.0 - smoothstep(0.88, 1.0, d);
    float fade = pow(max(inv, 0.0001), 0.6);
    float3 dark = float3(0.08, 0.32, 0.03), lime = float3(0.55, 1.0, 0.16), pale = float3(0.9, 1.0, 0.6);
    float gooA = goo * 0.8 * fade;
    float hazeA = haze * (1.0 - gooA);
    float3 rgb = dark * gooA + lime * skin * 1.3 * fade + pale * spec * 0.9 * fade + pale * flash
               + lime * goo * 0.25 * fade + float3(0.12, 0.24, 0.05) * hazeA;
    return float4(rgb * edge, saturate(gooA + hazeA) * edge) * input.Color.a;
}

// Sanguine: a white-hot flash bleeding into a crimson burst, blood-red spikes, a double crimson shock
// ring and a dark red mist that lingers.
float4 RoundImpactSanguinePS(PSInput input) : COLOR0
{
    float age = input.Color.b, seed = input.Color.g, heavy = step(0.5, input.Color.r);
    float2 p = (input.TexCoord - 0.5) * 2.0;
    float d = length(p);
    float inv = 1.0 - age;
    float heat, emit, n;
    FireBody(input.TexCoord, saturate(age * (1.3 - 0.25 * heavy)), seed, heat, emit, n);
    float ball = emit * (0.75 + 0.5 * heavy);
    float flash = exp(-d * d * 16.0) * saturate(1.0 - age / 0.16) * 2.0;
    float rays = Spikes(p, d, seed, 11.0, lerp(0.35, 1.0, 1.0 - inv * inv * inv), 0.5) * exp(-d * 0.9) * pow(max(inv, 0.0001), 1.3);
    float ring = ShockRing(d, age, 0.1, 0.95, 0.04) * 1.3 + ShockRing(d, saturate(age * 1.4 - 0.12), 0.05, 0.7, 0.025) * 0.8;
    float mist = smoothstep(0.0, 0.45, 1.0 - d * 1.15 + (n - 0.5) * 1.4) * smoothstep(0.08, 0.4, age) * pow(max(inv, 0.0001), 0.9) * 0.8;
    float edge = 1.0 - smoothstep(0.86, 1.0, d);
    float e = saturate(ball + flash);
    float mistA = mist * (1.0 - e) * edge;
    float3 crimson = float3(1.0, 0.08, 0.06);
    float3 ballRgb = Ramp4(heat, float3(0.35, 0.0, 0.02), float3(0.9, 0.04, 0.04), float3(1.0, 0.3, 0.2), float3(1.0, 0.88, 0.8)) * ball;
    float3 rgb = (ballRgb + float3(1.0, 0.9, 0.85) * flash + crimson * rays * 1.5 + crimson * ring * 1.5) * edge
               + float3(0.2, 0.0, 0.02) * mistA;
    return float4(rgb * 1.15, saturate(mistA + e * 0.2 * edge)) * input.Color.a;
}


technique RoundImpactStandard
{
    pass P0
    {
        PixelShader = compile PS_SHADERMODEL RoundImpactStandardPS();
    }
}

technique RoundImpactCobalt
{
    pass P0
    {
        PixelShader = compile PS_SHADERMODEL RoundImpactCobaltPS();
    }
}

technique RoundImpactBlight
{
    pass P0
    {
        PixelShader = compile PS_SHADERMODEL RoundImpactBlightPS();
    }
}

technique RoundImpactSanguine
{
    pass P0
    {
        PixelShader = compile PS_SHADERMODEL RoundImpactSanguinePS();
    }
}
