//
//  ReliefLight.swift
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

/// The one directional light of the 3D filters. It shines from the upper right, in front of the grid.
nonisolated struct ReliefLight: Sendable, Equatable
{
    /// The direction toward the light.
    static let Direction = simd_normalize(SIMD3<Float>(0.280, 0.423, 0.862))

    /// The matrix from scene coordinates to the light's view of the grid, for making shadows. It takes in every shape of a grid
    /// of this size.
    /// - Parameter SceneSize: Width and height of the grid in scene units.
    /// - Parameter Height: Height of the tallest shape.
    /// - Parameter Cell: Side of a cell, which is room for shapes that reach past the grid.
    /// - Returns: The matrix, and the width in scene units of what it takes in.
    static func ShadowProjection(SceneSize: SIMD2<Float>, Height: Float, Cell: Float) -> (Matrix: simd_float4x4, Width: Float)
    {
        let Middle = SIMD3<Float>(0, 0, Height / 2)
        let Radius = simd_length(SIMD3(SceneSize.x / 2 + Cell, SceneSize.y / 2 + Cell, Height / 2 + Cell))
        let Toward = Direction
        let Right = simd_normalize(simd_cross(SIMD3<Float>(0, 1, 0), Toward))
        let Up = simd_cross(Toward, Right)
        // Across and up run from -1 to 1; depth from 0, nearest the light, to 1.
        let X = SIMD4(Right / Radius, -simd_dot(Right, Middle) / Radius)
        let Y = SIMD4(Up / Radius, -simd_dot(Up, Middle) / Radius)
        let Z = SIMD4(-Toward / (2 * Radius), 0.5 + simd_dot(Toward, Middle) / (2 * Radius))
        let Matrix = simd_float4x4(rows: [X, Y, Z, SIMD4(0, 0, 0, 1)])
        return (Matrix, Radius * 2)
    }
}
