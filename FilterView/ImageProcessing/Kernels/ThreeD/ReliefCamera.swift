//
//  ReliefCamera.swift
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

/// The camera of the 3D filters. It circles a point just above the middle of the grid. Its distance is counted from the distance
/// at which the whole grid fits when seen face on, so the picture keeps its framing whatever its size.
nonisolated struct ReliefCamera: Sendable, Equatable
{
    /// Vertical field of view, in degrees.
    static let FieldOfView: Float = 40
    /// The point looked at until the view is moved.
    static let Home = SIMD3<Float>(0, 0, 0.5)
    /// The most the camera tilts up or down, in degrees.
    static let PitchLimit: Float = 86
    /// How far the camera turns for each point dragged, in degrees (0.005 radians, as in BumpCamG).
    static let DegreesPerPoint: Float = 0.005 * 180 / .pi
    /// The nearest and farthest the camera goes, in scene units.
    static let DistanceRange: ClosedRange<Float> = 1 ... 200

    /// Turn around the vertical axis, in degrees.
    var Yaw: Float = 0
    /// Turn around the horizontal axis, in degrees. Positive values look up from below.
    var Pitch: Float = 0
    /// Distance as a share of the distance that fits the grid. Less than 1 is closer.
    var Zoom: Float = 1
    /// How far the point looked at has been moved from `Home`, in scene units.
    var Pan = SIMD3<Float>(0, 0, 0)

    /// The point looked at.
    var Target: SIMD3<Float>
    {
        ReliefCamera.Home + Pan
    }

    /// Distance from the target at which a grid of this size fills the picture, with a small margin.
    /// - Parameter SceneSize: Width and height of the grid in scene units.
    /// - Parameter Aspect: Width of the picture divided by its height.
    static func FitDistance(SceneSize: SIMD2<Float>, Aspect: Float) -> Float
    {
        let HalfTangent = tan(FieldOfView * .pi / 360)
        return max(SceneSize.y * 0.5 / HalfTangent, SceneSize.x * 0.5 / (HalfTangent * Aspect)) * 1.1
    }

    /// Distance from the target.
    func Distance(SceneSize: SIMD2<Float>, Aspect: Float) -> Float
    {
        ReliefCamera.FitDistance(SceneSize: SceneSize, Aspect: Aspect) * Zoom
    }

    /// The camera's place and direction for a grid and picture of these sizes.
    func Viewpoint(SceneSize: SIMD2<Float>, Aspect: Float) -> ReliefViewpoint
    {
        ReliefViewpoint(Target: Target, Distance: Distance(SceneSize: SceneSize, Aspect: Aspect), Orientation: Rotation)
    }

    /// Where the camera is.
    func Position(SceneSize: SIMD2<Float>, Aspect: Float) -> SIMD3<Float>
    {
        Viewpoint(SceneSize: SceneSize, Aspect: Aspect).Position
    }

    /// The matrix from scene coordinates to Metal clip coordinates.
    func ViewProjection(SceneSize: SIMD2<Float>, Aspect: Float) -> simd_float4x4
    {
        Viewpoint(SceneSize: SceneSize, Aspect: Aspect).ViewProjection(Aspect: Aspect)
    }

    /// Turns the camera as the picture is dragged.
    /// - Parameter Right: Points dragged to the right.
    /// - Parameter Down: Points dragged down.
    mutating func Orbit(Right: Float, Down: Float)
    {
        Yaw = (Yaw - Right * ReliefCamera.DegreesPerPoint).remainder(dividingBy: 360)
        Pitch = min(max(Pitch - Down * ReliefCamera.DegreesPerPoint, -ReliefCamera.PitchLimit), ReliefCamera.PitchLimit)
    }

    /// Moves the picture along with a drag.
    /// - Parameter Right: Points dragged to the right.
    /// - Parameter Down: Points dragged down.
    /// - Parameter PictureHeight: Height in points at which the picture is shown.
    mutating func Move(Right: Float, Down: Float, PictureHeight: Float, SceneSize: SIMD2<Float>, Aspect: Float)
    {
        let Scale = 2 * Distance(SceneSize: SceneSize, Aspect: Aspect) * tan(ReliefCamera.FieldOfView * .pi / 360)
            / max(PictureHeight, 1)
        Pan += (Rotation.act(SIMD3(-Right, 0, 0)) + Rotation.act(SIMD3(0, Down, 0))) * Scale
    }

    /// Moves closer (a factor below 1) or farther away.
    mutating func Magnify(DistanceFactor: Float, SceneSize: SIMD2<Float>, Aspect: Float)
    {
        let Fit = ReliefCamera.FitDistance(SceneSize: SceneSize, Aspect: Aspect)
        let Wanted = Distance(SceneSize: SceneSize, Aspect: Aspect) * DistanceFactor
        Zoom = min(max(Wanted, ReliefCamera.DistanceRange.lowerBound), ReliefCamera.DistanceRange.upperBound) / Fit
    }

    init(Yaw: Float = 0, Pitch: Float = 0, Zoom: Float = 1)
    {
        self.Yaw = Yaw
        self.Pitch = Pitch
        self.Zoom = Zoom
    }

    /// The camera part of the way from this one to another, turning the short way round.
    /// - Parameter Share: 0 is this camera, 1 the other.
    func Toward(_ Other: ReliefCamera, Share: Float) -> ReliefCamera
    {
        var Between = self
        Between.Yaw = Yaw + (Other.Yaw - Yaw).remainder(dividingBy: 360) * Share
        Between.Pitch = Pitch + (Other.Pitch - Pitch) * Share
        Between.Zoom = Zoom + (Other.Zoom - Zoom) * Share
        Between.Pan = Pan + (Other.Pan - Pan) * Share
        return Between
    }

    /// The camera nearest to a viewpoint, for carrying on by hand from where a tour was. It cannot lean to one side, so that is
    /// dropped, as in BumpCamG.
    init(Approximating Viewpoint: ReliefViewpoint, SceneSize: SIMD2<Float>, Aspect: Float)
    {
        let Back = Viewpoint.Orientation.act(SIMD3<Float>(0, 0, 1))
        Yaw = atan2(Back.x, Back.z) * 180 / .pi
        Pitch = min(max(-asin(min(max(Back.y, -1), 1)) * 180 / .pi, -ReliefCamera.PitchLimit), ReliefCamera.PitchLimit)
        Zoom = Viewpoint.Distance / ReliefCamera.FitDistance(SceneSize: SceneSize, Aspect: Aspect)
        Pan = Viewpoint.Target - ReliefCamera.Home
    }

    /// The camera as filter options. Angles are kept to a tenth of a degree, the step of their sliders.
    var Options: [String: String]
    {
        func Text(_ Value: Float, Places: Double) -> String
        {
            "\((Double(Value) * Places).rounded() / Places)"
        }
        return ["YAW": Text(Yaw, Places: 10), "PITCH": Text(Pitch, Places: 10), "ZOOM": Text(Zoom, Places: 10000),
                "PANX": Text(Pan.x, Places: 1000), "PANY": Text(Pan.y, Places: 1000), "PANZ": Text(Pan.z, Places: 1000)]
    }

    private var Rotation: simd_quatf
    {
        simd_quatf(angle: Yaw * .pi / 180, axis: SIMD3(0, 1, 0)) * simd_quatf(angle: Pitch * .pi / 180, axis: SIMD3(1, 0, 0))
    }
}
