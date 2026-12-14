//
//  ReliefShaders.metal
//  FilterView
//
//  Created by Claude/Stuart Rankin on 12/13/26.
//
//  Copyright 2026 Stuart Rankin
//
//  Licensed under the Apache License, Version 2.0 (the "License");
//  you may not use this file except in compliance with the License.
//  You may obtain a copy of the License at
//
//      http://www.apache.org/licenses/LICENSE-2.0
//
//  Unless required by applicable law or agreed to in writing, software
//  distributed under the License is distributed on an "AS IS" BASIS,
//  WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
//  See the License for the specific language governing permissions and
//  limitations under the License.
//

#include <metal_stdlib>
using namespace metal;

// Draws a picture as a grid of shapes in 3D. `ReliefCells` first reduces the picture to one pixel per cell. The vertex stages then
// read each cell's color from that texture, and raise, stretch, or turn the shape to suit it. No vertex data is needed per cell.

// Laid out as `ReliefVertex` in Swift.
struct ReliefVertex
{
    float4 Position;
    float4 Normal;
};

// Laid out as `ReliefUniforms` in Swift.
struct ReliefUniforms
{
    float4x4 ViewProjection;
    float4 Grid;    // Columns, rows, cell size, shape size.
    float4 Height;  // Height of the tallest shape, height mode, invert, stretched from the floor.
    float4 Color;   // Color mode, posterize levels, turn by hue, flat surface seen from both sides.
    float4 Light;   // Direction toward the light, strength.
    float4x4 ShadowProjection;
    float4 Camera;      // Position.
    float4 Material;    // Metallic, roughness, shadows, width of a shadow map point.
    float4 Background;  // Linear color, reflected by shiny surfaces.
    float4x4 Sound;     // Sound levels, four to a column, low notes first.
    float4 Loudness;    // Average sound level.
};

struct ReliefFragment
{
    float4 Position [[position]];
    float3 Normal;
    float3 Color;
    float3 World;
    // 0 for a lit surface; otherwise the color is multiplied by this and not lit.
    float Unlit;
};

// Averages the part of the picture in each cell, using 6 x 6 samples of a suitably reduced copy of it. The source is
// premultiplied; the result is the color as it looks where it is not transparent.
kernel void ReliefCells(texture2d<float, access::sample> Source [[texture(0)]],
                        texture2d<float, access::write> Cells [[texture(1)]],
                        uint2 Position [[thread_position_in_grid]])
{
    constexpr sampler Sampler(coord::normalized, address::clamp_to_edge, filter::linear, mip_filter::linear);
    constexpr int Taps = 6;
    float2 Size = float2(Cells.get_width(), Cells.get_height());
    float Lod = max(log2(float(Source.get_width()) / Size.x / float(Taps)), 0.0);
    float4 Sum = 0.0;
    for (int Y = 0; Y < Taps; Y++)
    {
        for (int X = 0; X < Taps; X++)
        {
            float2 Within = (float2(X, Y) + 0.5) / float(Taps);
            Sum += Source.sample(Sampler, (float2(Position) + Within) / Size, level(Lod));
        }
    }
    float3 Color = Sum.a > 0.0 ? saturate(Sum.rgb / Sum.a) : float3(0.0);
    Cells.write(float4(Color, 1.0), Position);
}

static float3 ReliefLinear(float3 Color)
{
    float3 High = pow((Color + 0.055) / 1.055, float3(2.4));
    float3 Low = Color / 12.92;
    return select(Low, High, Color > 0.04045);
}

// Hue (0 to 1), saturation, and value.
static float3 ReliefHSV(float3 C)
{
    float4 K = float4(0.0, -1.0 / 3.0, 2.0 / 3.0, -1.0);
    float4 P = mix(float4(C.bg, K.wz), float4(C.gb, K.xy), step(C.b, C.g));
    float4 Q = mix(float4(P.xyw, C.r), float4(C.r, P.yzx), step(P.x, C.r));
    float D = Q.x - min(Q.w, Q.y);
    float E = 1.0e-10;
    return float3(abs(Q.z + (Q.w - Q.y) / (6.0 * D + E)), D / (Q.x + E), Q.x);
}

// A cell's color after the color mode.
static float3 ReliefColor(texture2d<float, access::read> Cells, constant ReliefUniforms &Uniforms, int2 Cell)
{
    float3 Color = Cells.read(uint2(Cell)).rgb;
    int Mode = int(Uniforms.Color.x);
    if (Mode == 1)
    {
        Color = float3(dot(Color, float3(0.299, 0.587, 0.114)));
    }
    else if (Mode == 2)
    {
        Color = floor(Color * Uniforms.Color.y + 0.5) / Uniforms.Color.y;
    }
    return Color;
}

// How loud the part of the sound is that a cell's color stands for: red is the lowest notes and violet the highest. Magenta
// runs back to red. Grays have no hue, so they follow the sound as a whole.
static float ReliefSound(float3 C, constant ReliefUniforms &Uniforms)
{
    float3 HSV = ReliefHSV(C);
    float Violet = 5.0 / 6.0;
    float Along = HSV.x <= Violet ? HSV.x / Violet : (1.0 - HSV.x) / (1.0 - Violet);
    float At = saturate(Along) * 15.0;
    int Low = min(int(At), 14);
    int High = Low + 1;
    float Level = mix(Uniforms.Sound[Low / 4][Low % 4], Uniforms.Sound[High / 4][High % 4], At - float(Low));
    float Colored = smoothstep(0.08, 0.3, HSV.y) * smoothstep(0.05, 0.15, HSV.z);
    return mix(Uniforms.Loudness.x, Level, Colored);
}

// The height of a shape of this color, in scene units. The modes are in the order of `ReliefHeightModes`. `Source` is the
// cell's color before the color mode, whose hue picks the sound.
static float ReliefHeight(float3 C, float3 Source, constant ReliefUniforms &Uniforms)
{
    int Mode = int(Uniforms.Height.y);
    if (Mode == 0)
    {
        return 0.0;
    }
    float Value = 0.0;
    switch (Mode)
    {
        case 1: Value = dot(C, float3(0.299, 0.587, 0.114)); break;
        case 2: Value = C.r; break;
        case 3: Value = C.g; break;
        case 4: Value = C.b; break;
        case 5: Value = ReliefHSV(C).y; break;
        case 6: Value = max(C.r, max(C.g, C.b)) - min(C.r, min(C.g, C.b)); break;
        case 7: Value = ReliefHSV(C).x; break;
        case 8: Value = ReliefSound(Source, Uniforms); break;
    }
    Value = saturate(Value);
    bool Inverted = Uniforms.Height.z > 0.5 && Mode != 8;
    return (Inverted ? 1.0 - Value : Value) * Uniforms.Height.x;
}

// The middle of a cell in the plane of the grid. Row 0 is the top of the picture.
static float2 ReliefCenter(int2 Cell, constant ReliefUniforms &Uniforms)
{
    return float2((float(Cell.x) - (Uniforms.Grid.x - 1.0) * 0.5),
                  ((Uniforms.Grid.y - 1.0) * 0.5 - float(Cell.y))) * Uniforms.Grid.z;
}

// Separate shapes, one in each cell.
vertex ReliefFragment ReliefVertexStage(const device ReliefVertex *Vertices [[buffer(0)]],
                                        constant ReliefUniforms &Uniforms [[buffer(1)]],
                                        texture2d<float, access::read> Cells [[texture(0)]],
                                        uint Vertex [[vertex_id]],
                                        uint Instance [[instance_id]])
{
    uint Columns = uint(Uniforms.Grid.x);
    int2 Cell = int2(Instance % Columns, Instance / Columns);
    float Side = Uniforms.Grid.z;
    float3 Color = ReliefColor(Cells, Uniforms, Cell);
    float Height = ReliefHeight(Color, Cells.read(uint2(Cell)).rgb, Uniforms);
    float3 Point = Vertices[Vertex].Position.xyz;
    float3 Normal = Vertices[Vertex].Normal.xyz;

    if (Uniforms.Color.z > 0.5)
    {
        // Clockwise by the hue of the cell, whatever the color mode: 0 is up.
        float Angle = -ReliefHSV(Cells.read(uint2(Cell)).rgb).x * 2.0 * M_PI_F;
        float2x2 Turn = float2x2(float2(cos(Angle), sin(Angle)), float2(-sin(Angle), cos(Angle)));
        Point.xy = Turn * Point.xy;
        Normal.xy = Turn * Normal.xy;
    }
    if (Uniforms.Height.w > 0.5)
    {
        // From the floor up to its height, with a little thickness even when that is nothing.
        float Across = Side * Uniforms.Grid.w;
        float Tall = max(Height, Side * 0.1);
        // A capped shape ends in a half ball or cone, which keeps its proportions and is flattened only when the whole shape is
        // shorter than it is. A normal's w is the cap's height as a share of the shape's width: negative on the body, positive on
        // the cap, and 0 for shapes without one. A position's w is the height above the body, also as a share of the width.
        float Mark = Vertices[Vertex].Normal.w;
        float Full = abs(Mark) * Across;
        // The body always keeps a little height: with none, a pyramid's faces would lie on each other and flicker.
        float Cap = min(Tall - Side * 0.03, Full);
        float Flat = Full > 0.0 ? Cap / Full : 1.0;
        float Body = Tall - Cap;
        Point.xy *= Across;
        Point.z = (Point.z + 0.5) * Body + Vertices[Vertex].Position.w * Across * Flat;
        // Stretching tilts sloping surfaces, such as a cone's, so their normals are scaled the opposite way. A cap is scaled
        // evenly apart from any flattening.
        Normal = normalize(Mark > 0.0 ? Normal / float3(1.0, 1.0, Flat)
                                      : Normal / float3(Across, Across, Body));
    }
    else
    {
        Point *= Side * Uniforms.Grid.w;
        Point.z += Height;
    }
    Point.xy += ReliefCenter(Cell, Uniforms);

    ReliefFragment Out;
    Out.Position = Uniforms.ViewProjection * float4(Point, 1.0);
    Out.Normal = Normal;
    Out.Color = ReliefLinear(Color);
    Out.World = Point;
    Out.Unlit = 0.0;
    return Out;
}

static float ReliefNodeHeight(texture2d<float, access::read> Cells, constant ReliefUniforms &Uniforms, int2 Node)
{
    int2 Inside = clamp(Node, int2(0), int2(Uniforms.Grid.xy) - 1);
    return ReliefHeight(ReliefColor(Cells, Uniforms, Inside), Cells.read(uint2(Inside)).rgb, Uniforms);
}

// The wireframes: each corner belongs to a cell or one of its neighbors to the right and below, and takes that cell's height and
// color, so that the cells join up.
vertex ReliefFragment ReliefWireVertexStage(const device ReliefVertex *Vertices [[buffer(0)]],
                                            constant ReliefUniforms &Uniforms [[buffer(1)]],
                                            texture2d<float, access::read> Cells [[texture(0)]],
                                            uint Vertex [[vertex_id]],
                                            uint Instance [[instance_id]])
{
    uint Columns = uint(Uniforms.Grid.x);
    int2 Cell = int2(Instance % Columns, Instance / Columns);
    float Side = Uniforms.Grid.z;
    int2 Node = Cell + int2(int(round(Vertices[Vertex].Position.x)), -int(round(Vertices[Vertex].Position.y)));
    // Past the edge, everything collapses onto the cell itself and draws nothing.
    if (Node.x < 0 || Node.y < 0 || Node.x >= int(Uniforms.Grid.x) || Node.y >= int(Uniforms.Grid.y))
    {
        Node = Cell;
    }
    float3 Color = ReliefColor(Cells, Uniforms, Node);
    float3 Point = float3(ReliefCenter(Node, Uniforms), ReliefHeight(Color, Cells.read(uint2(clamp(Node, int2(0), int2(Uniforms.Grid.xy) - 1))).rgb, Uniforms) + Vertices[Vertex].Position.w * Side);

    // The slope of the surface here, for lighting.
    float DX = (ReliefNodeHeight(Cells, Uniforms, Node + int2(1, 0))
                - ReliefNodeHeight(Cells, Uniforms, Node - int2(1, 0))) / (2.0 * Side);
    float DY = (ReliefNodeHeight(Cells, Uniforms, Node - int2(0, 1))
                - ReliefNodeHeight(Cells, Uniforms, Node + int2(0, 1))) / (2.0 * Side);

    ReliefFragment Out;
    Out.Position = Uniforms.ViewProjection * float4(Point, 1.0);
    Out.Normal = normalize(float3(-DX, -DY, 1.0));
    Out.Color = ReliefLinear(Color);
    Out.World = Point;
    Out.Unlit = Vertices[Vertex].Normal.w;
    return Out;
}

// The share of the light that reaches a point: 1 in the open, 0 in shadow, between at the edges.
static float ReliefShadow(depth2d<float> Map, constant ReliefUniforms &Uniforms, float3 World, float3 Normal)
{
    constexpr sampler Sampler(coord::normalized, address::clamp_to_edge, filter::linear, compare_func::less_equal);
    if (Uniforms.Material.z < 0.5)
    {
        return 1.0;
    }
    // Step off the surface, toward the side the light is on, so that it does not shade itself.
    float3 Away = dot(Normal, Uniforms.Light.xyz) < 0.0 ? -Normal : Normal;
    float3 Point = World + (Away + Uniforms.Light.xyz) * Uniforms.Material.w * 1.5;
    float4 Seen = Uniforms.ShadowProjection * float4(Point, 1.0);
    float2 Where = float2(Seen.x * 0.5 + 0.5, 0.5 - Seen.y * 0.5);
    float Texel = 1.0 / float(Map.get_width());
    float Sum = 0.0;
    for (int Y = -1; Y <= 1; Y++)
    {
        for (int X = -1; X <= 1; X++)
        {
            Sum += Map.sample_compare(Sampler, Where + float2(X, Y) * Texel, Seen.z);
        }
    }
    return Sum / 9.0;
}

// Lit as Godot lights a metallic and roughness material, so that BumpCamG's materials look the same here: Burley diffuse light,
// GGX highlights, an even light from all around, and the background reflected.
fragment float4 ReliefFragmentStage(ReliefFragment In [[stage_in]],
                                    constant ReliefUniforms &Uniforms [[buffer(1)]],
                                    depth2d<float> ShadowMap [[texture(0)]])
{
    if (In.Unlit > 0.0)
    {
        return float4(In.Color * In.Unlit, 1.0);
    }
    float Metallic = Uniforms.Material.x;
    float Roughness = Uniforms.Material.y;
    float3 Normal = normalize(In.Normal);
    float3 View = normalize(Uniforms.Camera.xyz - In.World);
    // A flat surface seen from behind is lit as that side.
    if (Uniforms.Color.w > 0.5 && dot(Normal, View) < 0.0)
    {
        Normal = -Normal;
    }
    float3 Light = Uniforms.Light.xyz;
    float3 Half = normalize(View + Light);
    float NdotL = saturate(dot(Normal, Light));
    float NdotV = max(dot(Normal, View), 1.0e-4);
    float NdotH = saturate(dot(Normal, Half));
    float LdotH = saturate(dot(Light, Half));
    float3 Diffuse = In.Color * (1.0 - Metallic);
    float3 Reflectance = mix(float3(0.04), In.Color, Metallic);

    float3 Result = Diffuse * 0.45;
    // The background, reflected.
    float4 A = Roughness * float4(-1.0, -0.0275, -0.572, 0.022) + float4(1.0, 0.0425, 1.04, -0.04);
    float B = min(A.x * A.x, exp2(-9.28 * NdotV)) * A.x + A.y;
    float2 Share = float2(-1.04, 1.04) * B + A.zw;
    Result += Uniforms.Background.rgb * (Reflectance * Share.x + Share.y);

    if (NdotL > 0.0 && Uniforms.Light.w > 0.0)
    {
        float Grazing = 2.0 * LdotH * LdotH * Roughness - 0.5;
        float Burley = (1.0 + Grazing * pow(1.0 - NdotV, 5.0)) * (1.0 + Grazing * pow(1.0 - NdotL, 5.0));
        float Alpha = Roughness * Roughness;
        float Spread = NdotH * Alpha;
        float K = Alpha / max(1.0 - NdotH * NdotH + Spread * Spread, 1.0e-7);
        float Distribution = K * K / M_PI_F;
        float Visibility = 0.5 / mix(2.0 * NdotL * NdotV, NdotL + NdotV, Alpha);
        float F90 = clamp(dot(Reflectance, float3(16.5)), Metallic, 1.0);
        float3 Fresnel = Reflectance + (F90 - Reflectance) * pow(1.0 - LdotH, 5.0);
        float3 Highlight = M_PI_F * Distribution * Visibility * Fresnel;
        float Reaches = ReliefShadow(ShadowMap, Uniforms, In.World, Normal);
        Result += (Diffuse * Burley + Highlight) * NdotL * Uniforms.Light.w * Reaches;
    }
    return float4(saturate(Result), 1.0);
}

// MARK: Showing a finished picture

struct ReliefShown
{
    float4 Position [[position]];
    float2 Coordinate;
};

/// A triangle that covers the viewport, which is set to where the picture goes.
vertex ReliefShown ReliefShowVertex(uint Vertex [[vertex_id]])
{
    float2 Corner = float2((Vertex << 1) & 2, Vertex & 2);
    ReliefShown Out;
    Out.Position = float4(Corner.x * 2 - 1, 1 - Corner.y * 2, 0, 1);
    Out.Coordinate = Corner;
    return Out;
}

fragment float4 ReliefShowFragment(ReliefShown In [[stage_in]], texture2d<float> Picture [[texture(0)]])
{
    constexpr sampler Smooth(filter::linear, address::clamp_to_edge);
    return Picture.sample(Smooth, In.Coordinate);
}
