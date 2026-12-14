//
//  ReliefRoute.swift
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

/// The tour's flight over the grid, planned well ahead of the camera and added to as it goes: evenly spaced places, so that moving along them is a constant speed,
/// with the heading and altitude at each. It is steered like a vehicle with a smallest turning circle, so that changes of course
/// are wide arcs and never reversals. As in BumpCamG.
nonisolated struct ReliefRoute: Sendable
{
    /// Distance flown each second, in scene units.
    static let Speed: Float = 0.9
    /// The smallest turning circle.
    static let TurnRadius: Float = 3.5
    /// Distance between places.
    static let Step: Float = 0.05
    /// How far along the route, ahead and behind, shapes are cleared. This also sets how gently the altitude changes.
    static let Lookahead: Float = 3
    /// Height kept above the shapes.
    static let Lift: Float = 1.6
    /// The most routes tried in looking for one that flies over every region.
    static let Attempts = 40

    private(set) var Places = [SIMD2<Float>]()
    /// In radians.
    private(set) var Headings = [Float]()
    private(set) var Altitudes = [Float]()
    /// What steering carries from one stretch of the route to the next.
    private var TurnRate: Float = 0
    private var Visited = Set<Int>()
    private var WantHigh = true

    /// Plans a flight lasting `Seconds` which goes from region to region until all have been visited, and again. Destinations are
    /// sometimes given up, leaving a region unseen, so routes are tried until one flies over them all.
    init(Field: ReliefHeightField, Seconds: Float, Using Generator: inout some RandomNumberGenerator)
    {
        let Count = Int((ReliefRoute.Speed * Seconds / ReliefRoute.Step).rounded())
        var Best: (Places: [SIMD2<Float>], Headings: [Float], TurnRate: Float, Visited: Set<Int>, WantHigh: Bool,
                   Seen: Int)? = nil
        for _ in 0 ..< ReliefRoute.Attempts
        {
            Places = []
            Headings = []
            TurnRate = 0
            Visited = []
            WantHigh = true
            Start(Field: Field, Using: &Generator)
            Steer(Field: Field, Count: Count, Using: &Generator)
            let Seen = ReliefRoute.RegionsSeen(Places, HalfExtent: Field.HalfExtent)
            if Seen > (Best?.Seen ?? 0)
            {
                Best = (Places, Headings, TurnRate, Visited, WantHigh, Seen)
            }
            if Seen == ReliefHeightField.RegionColumns * ReliefHeightField.RegionRows
            {
                break
            }
        }
        Places = Best?.Places ?? Places
        Headings = Best?.Headings ?? Headings
        TurnRate = Best?.TurnRate ?? TurnRate
        Visited = Best?.Visited ?? Visited
        WantHigh = Best?.WantHigh ?? WantHigh
        SetAltitudes(Field: Field)
    }

    /// Flies on from the end of the route for `Seconds` more, without a break in course or speed. Altitudes within `Lookahead`
    /// or so of the old end may change, so this is to be done while the camera is well short of it.
    /// - Parameter Dropping: Places to forget from the start of the route, which keeps a long flight from growing without end.
    mutating func Extend(Field: ReliefHeightField, Seconds: Float, Dropping: Int = 0, Using Generator: inout some RandomNumberGenerator)
    {
        let Dropped = min(max(Dropping, 0), max(Places.count - 1, 0))
        Places.removeFirst(Dropped)
        Headings.removeFirst(Dropped)
        Steer(Field: Field, Count: Places.count + Int((ReliefRoute.Speed * Seconds / ReliefRoute.Step).rounded()),
              Using: &Generator)
        SetAltitudes(Field: Field)
    }

    /// The number of regions some place lies in. A place off the picture counts for the region nearest to it.
    static func RegionsSeen(_ Places: [SIMD2<Float>], HalfExtent: SIMD2<Float>) -> Int
    {
        let Columns = ReliefHeightField.RegionColumns
        let Rows = ReliefHeightField.RegionRows
        let Size = simd_max(HalfExtent * 2, SIMD2(repeating: 0.001))
        return Set(Places.map
        {
            Place in
            let Share = simd_clamp((Place + HalfExtent) / Size, SIMD2(repeating: 0), SIMD2(repeating: 0.999))
            return Int(Share.y * Float(Rows)) * Columns + Int(Share.x * Float(Columns))
        }).count
    }

    /// True if the camera can reach a place by turning: it lies outside both circles the camera could be turning along.
    static func Reachable(From Place: SIMD2<Float>, Heading: Float, _ Spot: SIMD2<Float>) -> Bool
    {
        // A little margin for easing into the turn.
        let Radius = TurnRadius * 1.3
        let Side = SIMD2(-sin(Heading), cos(Heading)) * Radius
        return simd_distance(Spot, Place + Side) > Radius && simd_distance(Spot, Place - Side) > Radius
    }

    /// Puts the first place on the route.
    private mutating func Start(Field: ReliefHeightField, Using Generator: inout some RandomNumberGenerator)
    {
        Places.append(Field.BestSpot(Region: 0, WantHigh: false, Using: &Generator))
        Headings.append(Float.random(in: -.pi ... .pi, using: &Generator))
    }

    /// Flies on from the last place until there are `Count` of them.
    private mutating func Steer(Field: ReliefHeightField, Count: Int, Using Generator: inout some RandomNumberGenerator)
    {
        let RegionCount = ReliefHeightField.RegionColumns * ReliefHeightField.RegionRows
        let MostTurn = ReliefRoute.Step / ReliefRoute.TurnRadius
        // The most the rate of turning changes in one step.
        let TurnEase = MostTurn * 0.02
        let Bounds = Field.HalfExtent * 0.95
        guard var Place = Places.last,
              var Heading = Headings.last else
        {
            return
        }
        // A limit on destinations, in case none can be flown toward.
        var Tries = 0
        while Places.count < Count && Tries < Count
        {
            Tries += 1
            if Visited.count >= RegionCount
            {
                Visited.removeAll()
            }
            // The next destination is in a region not yet visited, reachable, and needing the gentlest turn.
            var BestSpot = SIMD2<Float>(0, 0)
            var BestRegion = 0
            var BestScore = Float.infinity
            for Region in (0 ..< RegionCount).filter({!Visited.contains($0)}).shuffled(using: &Generator)
            {
                let Spot = Field.BestSpot(Region: Region, WantHigh: WantHigh, Using: &Generator)
                let Course = atan2(Spot.y - Place.y, Spot.x - Place.x)
                var Score = abs((Course - Heading).remainder(dividingBy: 2 * .pi))
                if !ReliefRoute.Reachable(From: Place, Heading: Heading, Spot)
                {
                    // The least bad, if none can be reached.
                    Score += 100 - min(simd_distance(Place, Spot), 50)
                }
                if Score < BestScore
                {
                    BestScore = Score
                    BestSpot = Spot
                    BestRegion = Region
                }
                if Score < .pi * 0.5
                {
                    break
                }
            }
            Visited.insert(BestRegion)
            WantHigh.toggle()

            // Steer toward it. A destination is given up rather than circled.
            var Turned: Float = 0
            while simd_distance(Place, BestSpot) > 1 && Turned < .pi * 1.5 && Places.count < Count
            {
                var Wanted = atan2(BestSpot.y - Place.y, BestSpot.x - Place.x)
                // Never leave the picture: if the turn ahead would, curve back toward the middle.
                let Ahead = Place + SIMD2(cos(Heading), sin(Heading)) * ReliefRoute.TurnRadius * 2
                if abs(Ahead.x) > Bounds.x || abs(Ahead.y) > Bounds.y
                {
                    Wanted = atan2(-Place.y, -Place.x)
                }
                let Difference = (Wanted - Heading).remainder(dividingBy: 2 * .pi)
                // The fastest turn that can still ease to a stop on the wanted course.
                let Desired = min(MostTurn, (2 * TurnEase * abs(Difference)).squareRoot()) * (Difference < 0 ? -1 : 1)
                TurnRate += min(max(Desired - TurnRate, -TurnEase), TurnEase)
                Heading += TurnRate
                Turned += abs(TurnRate)
                Place += SIMD2(cos(Heading), sin(Heading)) * ReliefRoute.Step
                Places.append(Place)
                Headings.append(Heading)
            }
        }
    }

    /// The highest requirement within a wide stretch of the route, so that climbing starts well before an obstacle, then blurred.
    /// The blur is narrower than the stretch, so the smoothed line never dips below what is needed.
    private mutating func SetAltitudes(Field: ReliefHeightField)
    {
        let Count = Places.count
        let Needed = Places.map{Field.Clearance(At: $0) + ReliefRoute.Lift}
        let Window = Int(ReliefRoute.Lookahead / ReliefRoute.Step)
        var Heights = (0 ..< Count).map
        {
            Index in
            Needed[max(Index - Window, 0) ... min(Index + Window, Count - 1)].max() ?? 0
        }
        for _ in 0 ..< 3
        {
            Heights = ReliefRoute.Blurred(Heights, Radius: Window / 3)
        }
        Altitudes = Heights
    }

    private static func Blurred(_ Values: [Float], Radius: Int) -> [Float]
    {
        var Out = Values
        var Running = 0.0
        var Low = 0
        var High = -1
        for Index in Values.indices
        {
            while High < min(Index + Radius, Values.count - 1)
            {
                High += 1
                Running += Double(Values[High])
            }
            while Low < max(Index - Radius, 0)
            {
                Running -= Double(Values[Low])
                Low += 1
            }
            Out[Index] = Float(Running / Double(High - Low + 1))
        }
        return Out
    }
}
