//
//  PatternKernels.metal
//  FilterView
//
//  Created by Claude/Stuart Rankin on 12/12/26.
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

// Lines and checkerboard patterns painted into an image.
// Pixels in the pattern are replaced by the pattern color, including its alpha, so a fully transparent color cuts holes in the image.
// With blending on, the pattern color is instead laid over the image, which shows through as far as the color is transparent.
// Instead of a color, the pattern can show the image turned end over end: each pixel comes from the point opposite it through the
// center, so the top left corner shows what is at the bottom right.
// The other pixels are left as they are, or turned gray. Input and output textures are premultiplied. Position (0, 0) is the top left.
// Parameters (buffer 0), all floats:
//   0-3:  red, green, blue, alpha of the pattern color (0.0 - 1.0), not premultiplied.
//   4:    1 to turn the pixels outside the pattern gray, 0 to leave them.
//   5:    1 to blend the pattern color over the image, 0 to replace the pixels with it.
//   6:    1 to fill the pattern with the inverted image; the color and blending are then not used.
//   7:    line thickness, or the side of a checkerboard square, in pixels, at least 1.
//   8:    lines only: the gap between lines in pixels, at least 0.
//   9:    lines only: 1 for vertical lines, 0 for horizontal.

static float4 PatternPixel(texture2d<float, access::read> Input, uint2 Position, bool InPattern, constant float *Parameters)
{
    float4 Pixel = Input.read(Position);
    if (InPattern)
    {
        if (Parameters[6] > 0.5)
        {
            return Input.read(uint2(Input.get_width() - 1, Input.get_height() - 1) - Position);
        }
        float Alpha = Parameters[3];
        float4 Color = float4(float3(Parameters[0], Parameters[1], Parameters[2]) * Alpha, Alpha);
        // Both are premultiplied, so this is the usual "source over".
        return Parameters[5] > 0.5 ? Color + Pixel * (1.0 - Alpha) : Color;
    }
    if (Parameters[4] > 0.5)
    {
        // Rec. 709 brightness. It is linear in the color, so it is right for premultiplied values too.
        float Gray = dot(Pixel.rgb, float3(0.2126, 0.7152, 0.0722));
        return float4(float3(Gray), Pixel.a);
    }
    return Pixel;
}

kernel void PatternLines(texture2d<float, access::read> Input [[texture(0)]],
                         texture2d<float, access::write> Output [[texture(1)]],
                         constant float *Parameters [[buffer(0)]],
                         uint2 Position [[thread_position_in_grid]])
{
    if (Position.x >= Output.get_width() || Position.y >= Output.get_height())
    {
        return;
    }
    uint Thickness = uint(max(Parameters[7] + 0.5, 1.0));
    uint Gap = uint(max(Parameters[8] + 0.5, 0.0));
    uint Along = Parameters[9] > 0.5 ? Position.x : Position.y;
    bool InLine = Along % (Thickness + Gap) < Thickness;
    Output.write(PatternPixel(Input, Position, InLine, Parameters), Position);
}

kernel void PatternCheckerboard(texture2d<float, access::read> Input [[texture(0)]],
                                texture2d<float, access::write> Output [[texture(1)]],
                                constant float *Parameters [[buffer(0)]],
                                uint2 Position [[thread_position_in_grid]])
{
    if (Position.x >= Output.get_width() || Position.y >= Output.get_height())
    {
        return;
    }
    uint Size = uint(max(Parameters[7] + 0.5, 1.0));
    bool InSquare = ((Position.x / Size) + (Position.y / Size)) % 2 == 0;
    Output.write(PatternPixel(Input, Position, InSquare, Parameters), Position);
}
