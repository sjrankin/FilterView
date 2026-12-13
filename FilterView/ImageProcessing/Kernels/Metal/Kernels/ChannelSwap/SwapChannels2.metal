//
//  SwapChannels2.metal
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

// Builds each output channel from any input channel, in RGB or in CMYK.
// Parameters (buffer 0), all floats:
//   0:    0 for RGB, 1 for CMYK.
//   1-4:  the input channel used for output channel 1 to 4. RGB: 0 red, 1 green, 2 blue (the fourth is not used).
//         CMYK: 0 cyan, 1 magenta, 2 yellow, 3 black.
// Alpha is not changed. Input and output textures are premultiplied.
kernel void SwapChannels2(texture2d<float, access::read> Input [[texture(0)]],
                          texture2d<float, access::write> Output [[texture(1)]],
                          constant float *Parameters [[buffer(0)]],
                          uint2 Position [[thread_position_in_grid]])
{
    if (Position.x >= Output.get_width() || Position.y >= Output.get_height())
    {
        return;
    }
    float4 Pixel = Input.read(Position);
    float3 Color = Pixel.a > 0.0 ? saturate(Pixel.rgb / Pixel.a) : float3(0.0);
    uint4 From = uint4(uint(Parameters[1]), uint(Parameters[2]), uint(Parameters[3]), uint(Parameters[4]));
    float3 Result;
    if (Parameters[0] > 0.5)
    {
        float Black = 1.0 - max(Color.r, max(Color.g, Color.b));
        // Pure black has no cyan, magenta, or yellow.
        float3 Inks = Black < 1.0 ? (1.0 - Color - Black) / (1.0 - Black) : float3(0.0);
        float4 CMYK = float4(Inks, Black);
        float4 Swapped = float4(CMYK[From.x], CMYK[From.y], CMYK[From.z], CMYK[From.w]);
        Result = (1.0 - Swapped.xyz) * (1.0 - Swapped.w);
    }
    else
    {
        Result = float3(Color[From.x], Color[From.y], Color[From.z]);
    }
    Output.write(float4(Result * Pixel.a, Pixel.a), Position);
}
