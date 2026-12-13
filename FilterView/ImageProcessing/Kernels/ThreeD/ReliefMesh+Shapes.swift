//
//  ReliefMesh+Shapes.swift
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

nonisolated extension ReliefMesh
{
    /// The geometry for a shape. Every solid and flat shape fits in a cell of side 1 and faces +Z.
    static func Make(_ Shape: ReliefShape) -> ReliefMesh
    {
        switch Shape
        {
            case .Blocks:
                return Box()

            case .Spheres:
                return Sphere(Segments: 20, Rings: 10)

            case .Cones:
                return Cylinder(TopRadius: 0, Segments: 24)

            case .Pyramids:
                return Cylinder(TopRadius: 0, Segments: 4, Turn: .pi / 4)

            case .Cylinders:
                return Cylinder(TopRadius: 0.5, Segments: 24)

            case .Rings:
                return Prism(Outline: Polygon(32), Hole: Polygon(32, Radius: 0.3), Smooth: true)

            case .Squares:
                return Square()

            case .Circles:
                return Prism(Outline: Polygon(32), Smooth: true)

            case .Triangles:
                return Prism(Outline: Polygon(3, Start: .pi / 2))

            case .Diamonds:
                return Prism(Outline: Polygon(4))

            case .Hexagons:
                return Prism(Outline: Polygon(6))

            case .Stars:
                return Prism(Outline: Star(Points: 5, InnerShare: 0.42, Start: .pi / 2))

            case .HuePointers:
                // Points up at hue 0; the shader turns it.
                return Prism(Outline: [SIMD2(0, 0.5), SIMD2(-0.2, -0.5), SIMD2(0, -0.36), SIMD2(0.2, -0.5)])

            case .Wireframe:
                return ReliefMesh(Lines: Net(Lift: 0, Shade: 1))

            case .FilledWireframe:
                let Fill: [SIMD2<Float>] = [SIMD2(0, 0), SIMD2(1, 0), SIMD2(0, -1), SIMD2(1, 0), SIMD2(1, -1), SIMD2(0, -1)]
                // The wires are lifted a little so the fill does not hide them, and drawn darker than it.
                return ReliefMesh(Triangles: Fill.map{ReliefVertex(Position: SIMD4($0.x, $0.y, 0, 0), Normal: SIMD4(0, 0, 1, 0))},
                                  Lines: Net(Lift: 0.03, Shade: 0.35))
        }
    }

    /// The lines from a cell to the cells on its right and below it.
    private static func Net(Lift: Float, Shade: Float) -> [ReliefVertex]
    {
        let Ends: [SIMD2<Float>] = [SIMD2(0, 0), SIMD2(1, 0), SIMD2(0, 0), SIMD2(0, -1)]
        return Ends.map{ReliefVertex(Position: SIMD4($0.x, $0.y, 0, Lift), Normal: SIMD4(0, 0, 1, Shade))}
    }

    private static func Vertex(_ Position: SIMD3<Float>, _ Normal: SIMD3<Float>) -> ReliefVertex
    {
        ReliefVertex(Position: SIMD4(Position, 0), Normal: SIMD4(Normal, 0))
    }

    /// Four corners, in order around the face, as two triangles.
    private static func Face(_ A: ReliefVertex, _ B: ReliefVertex, _ C: ReliefVertex, _ D: ReliefVertex) -> [ReliefVertex]
    {
        [A, B, C, A, C, D]
    }

    private static func Box() -> ReliefMesh
    {
        // For each face: the way it faces, then two directions across it.
        let Faces: [(SIMD3<Float>, SIMD3<Float>, SIMD3<Float>)] =
        [
            (SIMD3(1, 0, 0), SIMD3(0, 1, 0), SIMD3(0, 0, 1)),
            (SIMD3(-1, 0, 0), SIMD3(0, 0, 1), SIMD3(0, 1, 0)),
            (SIMD3(0, 1, 0), SIMD3(0, 0, 1), SIMD3(1, 0, 0)),
            (SIMD3(0, -1, 0), SIMD3(1, 0, 0), SIMD3(0, 0, 1)),
            (SIMD3(0, 0, 1), SIMD3(1, 0, 0), SIMD3(0, 1, 0)),
            (SIMD3(0, 0, -1), SIMD3(0, 1, 0), SIMD3(1, 0, 0))
        ]
        return ReliefMesh(Triangles: Faces.flatMap
        {
            (Normal, Across, Up) in
            Face(Vertex((Normal - Across - Up) * 0.5, Normal), Vertex((Normal + Across - Up) * 0.5, Normal),
                 Vertex((Normal + Across + Up) * 0.5, Normal), Vertex((Normal - Across + Up) * 0.5, Normal))
        })
    }

    /// A single flat square facing the camera.
    private static func Square() -> ReliefMesh
    {
        let Front = SIMD3<Float>(0, 0, 1)
        return ReliefMesh(Triangles: Face(Vertex(SIMD3(-0.5, -0.5, 0), Front), Vertex(SIMD3(0.5, -0.5, 0), Front),
                                          Vertex(SIMD3(0.5, 0.5, 0), Front), Vertex(SIMD3(-0.5, 0.5, 0), Front)))
    }

    /// A ball of diameter 1.
    private static func Sphere(Segments: Int, Rings: Int) -> ReliefMesh
    {
        func Point(_ Ring: Int, _ Segment: Int) -> ReliefVertex
        {
            let Down = Float(Ring) / Float(Rings) * .pi
            let Around = Float(Segment) / Float(Segments) * 2 * .pi
            let Direction = SIMD3<Float>(sin(Down) * cos(Around), sin(Down) * sin(Around), cos(Down))
            return Vertex(Direction * 0.5, Direction)
        }
        var Made = [ReliefVertex]()
        for Ring in 0 ..< Rings
        {
            for Segment in 0 ..< Segments
            {
                Made += Face(Point(Ring, Segment), Point(Ring + 1, Segment), Point(Ring + 1, Segment + 1), Point(Ring, Segment + 1))
            }
        }
        return ReliefMesh(Triangles: Made)
    }

    /// A cylinder of length 1 along Z, of radius 0.5 at the back. A top radius of 0 makes a cone, or with four segments a pyramid.
    /// The sides are shaded as a curved surface, as BumpCamG shades them.
    private static func Cylinder(TopRadius: Float, Segments: Int, Turn: Float = 0) -> ReliefMesh
    {
        let BottomRadius: Float = 0.5
        func Side(_ Segment: Int, _ Radius: Float, _ Z: Float) -> ReliefVertex
        {
            let Angle = Turn + Float(Segment) / Float(Segments) * 2 * .pi
            let Out = SIMD3<Float>(cos(Angle), sin(Angle), 0)
            let Normal = simd_normalize(Out + SIMD3(0, 0, BottomRadius - TopRadius))
            return Vertex(Out * Radius + SIMD3(0, 0, Z), Normal)
        }
        var Made = [ReliefVertex]()
        for Segment in 0 ..< Segments
        {
            Made += Face(Side(Segment, BottomRadius, -0.5), Side(Segment + 1, BottomRadius, -0.5),
                         Side(Segment + 1, TopRadius, 0.5), Side(Segment, TopRadius, 0.5))
            for (Radius, Z) in [(TopRadius, Float(0.5)), (BottomRadius, Float(-0.5))] where Radius > 0
            {
                let Normal = SIMD3<Float>(0, 0, Z > 0 ? 1 : -1)
                Made.append(Vertex(SIMD3(0, 0, Z), Normal))
                for Corner in [Segment, Segment + 1]
                {
                    let Place = Side(Corner, Radius, Z).Position
                    Made.append(Vertex(SIMD3(Place.x, Place.y, Place.z), Normal))
                }
            }
        }
        return ReliefMesh(Triangles: Made)
    }

    /// The corners of a regular polygon, counterclockwise.
    private static func Polygon(_ Points: Int, Radius: Float = 0.5, Start: Float = 0) -> [SIMD2<Float>]
    {
        (0 ..< Points).map
        {
            let Angle = Start + Float($0) / Float(Points) * 2 * .pi
            return SIMD2(cos(Angle), sin(Angle)) * Radius
        }
    }

    /// The corners of a star, counterclockwise, alternating between its tips and its inner corners.
    private static func Star(Points: Int, InnerShare: Float, Start: Float) -> [SIMD2<Float>]
    {
        (0 ..< Points * 2).map
        {
            let Radius: Float = $0.isMultiple(of: 2) ? 0.5 : 0.5 * InnerShare
            let Angle = Start + Float($0) / Float(Points * 2) * 2 * .pi
            return SIMD2(cos(Angle), sin(Angle)) * Radius
        }
    }

    /// An outline pushed out from z = -0.5 to 0.5. The outline must be counterclockwise and visible from the origin all round.
    /// - Parameter Hole: An inner outline with as many corners, which makes a ring.
    /// - Parameter Smooth: True to shade the walls as a curved surface.
    private static func Prism(Outline: [SIMD2<Float>], Hole: [SIMD2<Float>] = [], Smooth: Bool = false) -> ReliefMesh
    {
        var Made = [ReliefVertex]()
        let Front = SIMD3<Float>(0, 0, 1)
        for Index in Outline.indices
        {
            let Next = (Index + 1) % Outline.count
            let A = Outline[Index]
            let B = Outline[Next]
            let InnerA = Hole.isEmpty ? SIMD2<Float>(0, 0) : Hole[Index]
            let InnerB = Hole.isEmpty ? SIMD2<Float>(0, 0) : Hole[Next]
            // The front and back.
            for (Z, Normal) in [(Float(0.5), Front), (Float(-0.5), -Front)]
            {
                if Hole.isEmpty
                {
                    Made += [Vertex(SIMD3(0, 0, Z), Normal), Vertex(SIMD3(A, Z), Normal), Vertex(SIMD3(B, Z), Normal)]
                }
                else
                {
                    Made += Face(Vertex(SIMD3(InnerA, Z), Normal), Vertex(SIMD3(A, Z), Normal),
                                 Vertex(SIMD3(B, Z), Normal), Vertex(SIMD3(InnerB, Z), Normal))
                }
            }
            // The outer wall, and the inner wall of a ring, which faces the middle.
            var Walls = [(A, B, Float(1))]
            if !Hole.isEmpty
            {
                Walls.append((InnerB, InnerA, Float(-1)))
            }
            for (From, To, Facing) in Walls
            {
                let Edge = To - From
                let Flat = simd_normalize(SIMD3(Edge.y, -Edge.x, 0))
                let FromNormal = Smooth ? SIMD3(simd_normalize(From) * Facing, 0) : Flat
                let ToNormal = Smooth ? SIMD3(simd_normalize(To) * Facing, 0) : Flat
                Made += Face(Vertex(SIMD3(From, 0.5), FromNormal), Vertex(SIMD3(To, 0.5), ToNormal),
                             Vertex(SIMD3(To, -0.5), ToNormal), Vertex(SIMD3(From, -0.5), FromNormal))
            }
        }
        return ReliefMesh(Triangles: Made)
    }
}
