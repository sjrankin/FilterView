//
//  ReliefTour.swift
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

/// The tour: a glide from where the camera was to the start of the route, then a low flight along it that goes on until it is
/// stopped, with more of the route planned as the camera nears its end. In flight the camera looks down at the picture, and turns back toward its middle near the edges, so that it does
/// not look past them. (BumpCamG looks level, straight ahead.)
nonisolated struct ReliefTour: Sendable
{
    /// Length of each stretch of route planned.
    static let StretchSeconds: Double = 240
    /// More is planned when less than this much of the route is left.
    static let PlanAheadSeconds: Double = 60
    /// Route kept behind the camera. The rest is forgotten.
    static let KeptSeconds: Double = 30
    /// Length of the glide to the route.
    static let GlideSeconds: Double = 2.5
    /// How far in front of the camera it looks.
    static let LookDistance: Float = 3
    /// The most and least the camera looks below level in flight, in radians.
    static let MostTilt: Float = 46 * .pi / 180
    static let LeastTilt: Float = 8 * .pi / 180
    /// The fastest the camera turns its gaze, in radians per second.
    static let GazeRate: Float = 50 * .pi / 180
    /// The camera starts turning toward the middle this share of the way from it to an edge, and looks right at it by `GazeInward`.
    static let GazeAhead: Float = 0.2
    static let GazeInward: Float = 0.75

    private(set) var Route: ReliefRoute
    /// The way the camera looks across the picture at each of the route's places, in radians. It follows the course, but not past
    /// the edges.
    private(set) var Gazes: [Float]
    /// Places forgotten from the start of the route.
    private(set) var Dropped = 0
    private let Field: ReliefHeightField
    /// Half the width and height of the grid flown over.
    private let HalfExtent: SIMD2<Float>
    let Start: ReliefViewpoint

    init(Field: ReliefHeightField, From Start: ReliefViewpoint,
         Using Generator: inout some RandomNumberGenerator)
    {
        Route = ReliefRoute(Field: Field, Seconds: Float(ReliefTour.StretchSeconds), Using: &Generator)
        Gazes = ReliefTour.Gazes(Route, HalfExtent: Field.HalfExtent)
        HalfExtent = Field.HalfExtent
        self.Start = Start
        self.Field = Field
    }

    /// Plans a tour with a route of its own, away from the main actor.
    @concurrent static func Planned(Field: ReliefHeightField, From Start: ReliefViewpoint) async -> ReliefTour
    {
        var Generator = SystemRandomNumberGenerator()
        return ReliefTour(Field: Field, From: Start, Using: &Generator)
    }

    /// Places flown each second.
    private static let Rate = Double(ReliefRoute.Speed / ReliefRoute.Step)

    /// The camera's place along the whole flight, counting forgotten places, a number of seconds after the start.
    private static func Flown(_ Seconds: Double) -> Double
    {
        max(Seconds - GlideSeconds, 0) * Rate
    }

    /// True when the camera is near enough to the end of the route that more should be planned.
    func NeedsMore(After Seconds: Double) -> Bool
    {
        Double(Dropped + Route.Places.count) - ReliefTour.Flown(Seconds) < ReliefTour.PlanAheadSeconds * ReliefTour.Rate
    }

    /// Plans another stretch of route, and forgets what is well behind the camera.
    mutating func Extend(After Seconds: Double, Using Generator: inout some RandomNumberGenerator)
    {
        let Behind = Int(ReliefTour.Flown(Seconds) - ReliefTour.KeptSeconds * ReliefTour.Rate) - Dropped
        let Dropping = min(max(Behind, 0), max(Route.Places.count - 1, 0))
        Route.Extend(Field: Field, Seconds: Float(ReliefTour.StretchSeconds), Dropping: Dropping, Using: &Generator)
        Dropped += Dropping
        Gazes = ReliefTour.Gazes(Route, HalfExtent: HalfExtent)
    }

    /// `Extend(After:Using:)` away from the main actor.
    @concurrent func Extended(After Seconds: Double) async -> ReliefTour
    {
        var Generator = SystemRandomNumberGenerator()
        var Longer = self
        Longer.Extend(After: Seconds, Using: &Generator)
        return Longer
    }

    /// Where the camera is a number of seconds after the start.
    func Viewpoint(After Seconds: Double) -> ReliefViewpoint
    {
        if Seconds < ReliefTour.GlideSeconds
        {
            return Start.Toward(Along(0), Share: ReliefTour.Eased(Seconds / ReliefTour.GlideSeconds))
        }
        return Along(ReliefTour.Flown(Seconds) - Double(Dropped))
    }

    /// The viewpoint a number of places along the route that is kept.
    private func Along(_ Places: Double) -> ReliefViewpoint
    {
        let Last = Route.Places.count - 1
        let Position = min(max(Places, 0), Double(Last))
        let Index = max(min(Int(Position), Last - 1), 0)
        let Next = min(Index + 1, Last)
        let Part = Float(Position - Double(Index))
        let Place = simd_mix(Route.Places[Index], Route.Places[Next], SIMD2(repeating: Part))
        // Gazes are not wrapped, so they can be mixed.
        let Gaze = simd_mix(Gazes[Index], Gazes[Next], Part)
        let Altitude = simd_mix(Route.Altitudes[Index], Route.Altitudes[Next], Part)
        // Level along the gaze, then tipped down about the camera's own left to right.
        let Orientation = ReliefViewpoint.Level(Heading: Gaze) * simd_quatf(angle: -ReliefTour.Tilt(At: Place, Altitude: Altitude, HalfExtent: HalfExtent),
                                                                                         axis: SIMD3(1, 0, 0))
        // The camera is `LookDistance` behind what it looks at, so it is right over the route.
        let Target = SIMD3(Place.x, Place.y, Altitude) - Orientation.act(SIMD3(0, 0, ReliefTour.LookDistance))
        return ReliefViewpoint(Target: Target, Distance: ReliefTour.LookDistance, Orientation: Orientation)
    }

    /// How far below level to look: at the picture a little way ahead, and less steeply the farther the camera is from the
    /// picture's inner part, so that it still sees the picture from outside it.
    static func Tilt(At Place: SIMD2<Float>, Altitude: Float, HalfExtent: SIMD2<Float>) -> Float
    {
        let Away = simd_distance(Place, simd_clamp(Place, HalfExtent * -0.5, HalfExtent * 0.5))
        let Reach = max(LookDistance, Away + 2)
        return min(max(atan2(Altitude, Reach), LeastTilt), MostTilt)
    }

    /// Where to look from each place: ahead, or nearer an edge, toward the middle. The gaze turns no faster than `GazeRate`, and
    /// eases into and out of turns.
    static func Gazes(_ Route: ReliefRoute, HalfExtent: SIMD2<Float>) -> [Float]
    {
        let Half = simd_max(HalfExtent, SIMD2(repeating: 0.001))
        let MostTurn = GazeRate * ReliefRoute.Step / ReliefRoute.Speed
        var Out = [Float]()
        Out.reserveCapacity(Route.Places.count)
        for (Place, Course) in zip(Route.Places, Route.Headings)
        {
            let Edge = simd_reduce_max(simd_abs(Place) / Half)
            let Share = simd_smoothstep(GazeAhead, GazeInward, Edge)
            let Ahead = Place + SIMD2(cos(Course), sin(Course)) * LookDistance
            let Spot = simd_mix(Ahead, SIMD2(0, 0), SIMD2(repeating: Share))
            var Wanted = Course
            if simd_distance(Spot, Place) > 0.001
            {
                Wanted = atan2(Spot.y - Place.y, Spot.x - Place.x)
            }
            guard let Last = Out.last else
            {
                Out.append(Wanted)
                continue
            }
            let Difference = (Wanted - Last).remainder(dividingBy: 2 * .pi)
            Out.append(Last + min(max(Difference, -MostTurn), MostTurn))
        }
        // An average over two seconds rounds off the corners.
        let Radius = Int((ReliefRoute.Speed / ReliefRoute.Step).rounded())
        return Out.indices.map
        {
            Index in
            let Near = Out[max(Index - Radius, 0) ... min(Index + Radius, Out.count - 1)]
            return Near.reduce(0, +) / Float(Near.count)
        }
    }

    /// Slow at both ends.
    private static func Eased(_ Share: Double) -> Float
    {
        let S = Float(min(max(Share, 0), 1))
        return S < 0.5 ? 2 * S * S : 1 - 2 * (1 - S) * (1 - S)
    }
}
