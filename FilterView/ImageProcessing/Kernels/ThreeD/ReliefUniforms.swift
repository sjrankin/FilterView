//
//  ReliefUniforms.swift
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

import Foundation
import simd

/// Values that are the same for a whole 3D picture. Laid out as `ReliefUniforms` in `ReliefShaders.metal`.
nonisolated struct ReliefUniforms: Sendable
{
    var ViewProjection: simd_float4x4
    /// Columns, rows, side of a cell, and the size of a shape as a share of its cell.
    var Grid: SIMD4<Float>
    /// Height of the tallest shape, the height mode, 1 to invert the height, and 1 if the shape is stretched up from the floor.
    var Height: SIMD4<Float>
    /// The color mode, the levels of the posterized mode, and 1 to turn each shape by its color's hue, and 1 if the surface
    /// is flat and seen from both sides.
    var Color: SIMD4<Float>
    /// The direction toward the light, then its strength.
    var Light: SIMD4<Float>
    /// From scene coordinates to the light's view, for shadows.
    var ShadowProjection: simd_float4x4
    /// Where the camera is.
    var Camera: SIMD4<Float>
    /// Metallic, roughness, 1 to cast shadows, and the width in scene units of one point of the shadow map.
    var Material: SIMD4<Float>
    /// The background color as amounts of light, which shiny surfaces reflect.
    var Background: SIMD4<Float>
    /// The sound levels, four to a column, from low notes to high.
    var Sound: simd_float4x4
    /// The average sound level.
    var Loudness: SIMD4<Float>
}
