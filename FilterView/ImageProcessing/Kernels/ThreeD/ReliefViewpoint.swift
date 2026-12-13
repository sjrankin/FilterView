//
//  ReliefViewpoint.swift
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

/// Where the 3D camera is and which way it faces: it looks at `Target` from `Distance` away, turned by `Turn`. The camera the user
/// moves and the tour's flight both come down to this.
nonisolated struct ReliefViewpoint: Sendable, Equatable
{
    var Target: SIMD3<Float>
    var Distance: Float
    /// The turn, as a quaternion's parts, from the camera's directions (right, up, and toward the viewer) to the scene's.
    var Turn: SIMD4<Float>

    init(Target: SIMD3<Float>, Distance: Float, Orientation: simd_quatf)
    {
        self.Target = Target
        self.Distance = Distance
        Turn = Orientation.vector
    }

    var Orientation: simd_quatf
    {
        simd_quatf(vector: Turn)
    }

    /// Where the camera is.
    var Position: SIMD3<Float>
    {
        Target + Orientation.act(SIMD3(0, 0, Distance))
    }

    /// Looking level along a heading in the plane of the grid, with the height of the shapes as up.
    /// - Parameter Heading: In radians, 0 toward the right of the picture and a quarter turn toward its top.
    static func Level(Heading: Float) -> simd_quatf
    {
        let Right = SIMD3<Float>(sin(Heading), -cos(Heading), 0)
        let Back = SIMD3<Float>(-cos(Heading), -sin(Heading), 0)
        return simd_quatf(simd_float3x3(columns: (Right, SIMD3(0, 0, 1), Back)))
    }

    /// The viewpoint part of the way from this one to another.
    /// - Parameter Share: 0 is this viewpoint, 1 the other.
    func Toward(_ Other: ReliefViewpoint, Share: Float) -> ReliefViewpoint
    {
        ReliefViewpoint(Target: simd_mix(Target, Other.Target, SIMD3(repeating: Share)),
                        Distance: Distance + (Other.Distance - Distance) * Share,
                        Orientation: simd_slerp(Orientation, Other.Orientation, Share))
    }

    /// The matrix from scene coordinates to Metal clip coordinates.
    /// - Parameter Aspect: Width of the picture divided by its height.
    func ViewProjection(Aspect: Float) -> simd_float4x4
    {
        // The view matrix undoes the camera's turn and then its position.
        var Move = matrix_identity_float4x4
        Move.columns.3 = SIMD4(-Position, 1)

        let Near: Float = 0.1
        let Far: Float = 500
        let ScaleY = 1 / tan(ReliefCamera.FieldOfView * .pi / 360)
        let Depth = Far / (Near - Far)
        let Projection = simd_float4x4(columns: (SIMD4(ScaleY / Aspect, 0, 0, 0),
                                                 SIMD4(0, ScaleY, 0, 0),
                                                 SIMD4(0, 0, Depth, -1),
                                                 SIMD4(0, 0, Near * Depth, 0)))
        return Projection * simd_float4x4(Orientation.inverse) * Move
    }

    /// The viewpoint as a filter option, so that live video can be drawn from it. It is not saved.
    var Text: String
    {
        [Target.x, Target.y, Target.z, Distance, Turn.x, Turn.y, Turn.z, Turn.w].map{"\($0)"}.joined(separator: ",")
    }

    /// - Returns: `nil` unless the text is as `Text` gives it.
    init?(Text: String)
    {
        let Values = Text.split(separator: ",").compactMap{Float($0)}
        guard Values.count == 8 else
        {
            return nil
        }
        Target = SIMD3(Values[0], Values[1], Values[2])
        Distance = Values[3]
        Turn = SIMD4(Values[4], Values[5], Values[6], Values[7])
    }
}
