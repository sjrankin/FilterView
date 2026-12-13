//
//  SVGContours.swift
//  FilterView
//
//  Created by Claude/Stuart Rankin on 11/27/26.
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

/// The geometry of tracing: following the edges between pixels into outlines, straightening their stair steps, and writing them as
/// SVG path data. Points are on the corners between pixels: (0, 0) is the top left corner of the picture, and (width, height) the
/// bottom right.
nonisolated enum SVGContours
{
    struct Point: Equatable, Sendable
    {
        var X: Double
        var Y: Double
    }

    /// A traced line: its points, and whether its end joins its start.
    struct Outline: Sendable
    {
        var Points: [Point]
        var Closed: Bool
    }

    // MARK: Tracing

    /// Traces the outlines of an area: every place where a pixel inside it meets one outside it (or the edge of the picture). Drawn
    /// filled with the even-odd rule, the outlines cover exactly the area, holes and islands in holes included.
    /// - Parameter Inside: For every pixel, row by row, whether it is in the area.
    static func Areas(Inside: [Bool], Width: Int, Height: Int) -> [Outline]
    {
        var Graph = DirectedEdges(Columns: Width + 1)
        for Y in 0 ..< Height
        {
            for X in 0 ..< Width where Inside[Y * Width + X]
            {
                // Each side of the pixel that faces outside the area, going around the pixel clockwise as seen.
                if Y == 0 || !Inside[(Y - 1) * Width + X]
                {
                    Graph.Add(X, Y, X + 1, Y)
                }
                if X == Width - 1 || !Inside[Y * Width + X + 1]
                {
                    Graph.Add(X + 1, Y, X + 1, Y + 1)
                }
                if Y == Height - 1 || !Inside[(Y + 1) * Width + X]
                {
                    Graph.Add(X + 1, Y + 1, X, Y + 1)
                }
                if X == 0 || !Inside[Y * Width + X - 1]
                {
                    Graph.Add(X, Y + 1, X, Y)
                }
            }
        }
        return Graph.Walk()
    }

    /// Traces every border between two regions, once each, as lines. The edge of the picture is not a border.
    /// - Parameter Labels: The region of every pixel, row by row.
    static func Borders(Labels: [UInt8], Width: Int, Height: Int) -> [Outline]
    {
        var Graph = UndirectedEdges(Columns: Width + 1)
        for Y in 0 ..< Height
        {
            for X in 0 ..< Width
            {
                let Here = Labels[Y * Width + X]
                if X + 1 < Width && Labels[Y * Width + X + 1] != Here
                {
                    Graph.Add(X + 1, Y, X + 1, Y + 1)
                }
                if Y + 1 < Height && Labels[(Y + 1) * Width + X] != Here
                {
                    Graph.Add(X, Y + 1, X + 1, Y + 1)
                }
            }
        }
        return Graph.Walk()
    }

    /// Edges that go one way, at most two leaving any corner, followed into closed loops.
    private struct DirectedEdges
    {
        let Columns: Int
        var Leaving = [Int: [Int]]()

        init(Columns: Int)
        {
            self.Columns = Columns
        }

        mutating func Add(_ FromX: Int, _ FromY: Int, _ ToX: Int, _ ToY: Int)
        {
            Leaving[FromY * Columns + FromX, default: []].append(ToY * Columns + ToX)
        }

        /// Follows the edges into loops, using each once. Where two edges leave a corner (two pixels of the area touching only at
        /// the corner) the loop turns right, which keeps such pixels apart.
        mutating func Walk() -> [Outline]
        {
            var Found = [Outline]()
            let Starts = Leaving.keys.sorted()
            for Start in Starts
            {
                while let First = Leaving[Start]?.first
                {
                    var Points = [Start]
                    Take(Start, First)
                    var Previous = Start
                    var Current = First
                    while Current != Start
                    {
                        Points.append(Current)
                        guard let Next = Choose(From: Current, After: Previous) else
                        {
                            break
                        }
                        Take(Current, Next)
                        Previous = Current
                        Current = Next
                    }
                    Found.append(Outline(Points: Points.map{Corner($0, Columns)}, Closed: true))
                }
            }
            return Found
        }

        private mutating func Take(_ From: Int, _ To: Int)
        {
            guard var Edges = Leaving[From],
                  let Index = Edges.firstIndex(of: To) else
            {
                return
            }
            Edges.remove(at: Index)
            Leaving[From] = Edges.isEmpty ? nil : Edges
        }

        private func Choose(From Current: Int, After Previous: Int) -> Int?
        {
            guard let Edges = Leaving[Current], !Edges.isEmpty else
            {
                return nil
            }
            return Edges.max{Turn(Previous, Current, $0, Columns) < Turn(Previous, Current, $1, Columns)}
        }
    }

    /// Edges that go both ways, any number meeting at a corner, followed into lines that end where three or more borders meet.
    private struct UndirectedEdges
    {
        let Columns: Int
        var Touching = [Int: [Int]]()

        init(Columns: Int)
        {
            self.Columns = Columns
        }

        mutating func Add(_ AX: Int, _ AY: Int, _ BX: Int, _ BY: Int)
        {
            let A = AY * Columns + AX
            let B = BY * Columns + BX
            Touching[A, default: []].append(B)
            Touching[B, default: []].append(A)
        }

        /// Follows the edges into lines, using each once: first from the corners where a line must start (an end, or where three or
        /// four borders meet), going straight on where it can, then around whatever loops are left.
        mutating func Walk() -> [Outline]
        {
            var Found = [Outline]()
            let Ends = Touching.filter{$0.value.count != 2}.keys.sorted()
            for Start in Ends
            {
                while let First = Touching[Start]?.first
                {
                    Found.append(Follow(Start, First))
                }
            }
            for Start in Touching.keys.sorted()
            {
                while let First = Touching[Start]?.first
                {
                    Found.append(Follow(Start, First))
                }
            }
            return Found
        }

        private mutating func Follow(_ Start: Int, _ First: Int) -> Outline
        {
            var Points = [Start]
            Take(Start, First)
            var Current = First
            while true
            {
                Points.append(Current)
                // A line stops where borders meet, so each border between two regions is one line.
                guard Current != Start,
                      let Edges = Touching[Current], Edges.count == 1 else
                {
                    break
                }
                let Next = Edges[0]
                Take(Current, Next)
                Current = Next
            }
            let Closed = Points.count > 2 && Points.first == Points.last
            if Closed
            {
                Points.removeLast()
            }
            return Outline(Points: Points.map{Corner($0, Columns)}, Closed: Closed)
        }

        private mutating func Take(_ A: Int, _ B: Int)
        {
            Remove(A, B)
            Remove(B, A)
        }

        private mutating func Remove(_ From: Int, _ To: Int)
        {
            guard var Edges = Touching[From],
                  let Index = Edges.firstIndex(of: To) else
            {
                return
            }
            Edges.remove(at: Index)
            Touching[From] = Edges.isEmpty ? nil : Edges
        }
    }

    /// The point of a corner number.
    private static func Corner(_ Number: Int, _ Columns: Int) -> Point
    {
        Point(X: Double(Number % Columns), Y: Double(Number / Columns))
    }

    /// How sharply the way turns going from A through B to C: positive to the right (as seen, with y going down), 0 straight on,
    /// negative to the left.
    private static func Turn(_ A: Int, _ B: Int, _ C: Int, _ Columns: Int) -> Int
    {
        let In = (B % Columns - A % Columns, B / Columns - A / Columns)
        let Out = (C % Columns - B % Columns, C / Columns - B / Columns)
        return In.0 * Out.1 - In.1 * Out.0
    }

    // MARK: Straightening

    /// Straightens an outline's stair steps: points on a straight run are dropped, then the line is simplified so no point moves more
    /// than `Tolerance` from it (Douglas-Peucker).
    static func Simplified(_ Line: Outline, Tolerance: Double) -> Outline
    {
        var Points = WithoutStraightRuns(Line.Points, Closed: Line.Closed)
        guard Points.count > 3, Tolerance > 0 else
        {
            return Outline(Points: Points, Closed: Line.Closed)
        }
        if Line.Closed
        {
            // A loop is cut in two at the point farthest from its first, and each half simplified.
            let Far = Points.indices.max{Distance(Points[$0], Points[0]) < Distance(Points[$1], Points[0])} ?? 0
            let One = Reduce(Array(Points[0 ... Far]), Tolerance)
            let Two = Reduce(Array(Points[Far...]) + [Points[0]], Tolerance)
            Points = One + Two.dropFirst().dropLast()
        }
        else
        {
            Points = Reduce(Points, Tolerance)
        }
        return Outline(Points: Points, Closed: Line.Closed)
    }

    private static func WithoutStraightRuns(_ Points: [Point], Closed: Bool) -> [Point]
    {
        guard Points.count > 2 else
        {
            return Points
        }
        var Kept = [Point]()
        let Count = Points.count
        for Index in 0 ..< Count
        {
            if !Closed && (Index == 0 || Index == Count - 1)
            {
                Kept.append(Points[Index])
                continue
            }
            let Before = Points[(Index + Count - 1) % Count]
            let Here = Points[Index]
            let After = Points[(Index + 1) % Count]
            let Cross = (Here.X - Before.X) * (After.Y - Here.Y) - (Here.Y - Before.Y) * (After.X - Here.X)
            if abs(Cross) > 1e-9
            {
                Kept.append(Here)
            }
        }
        return Kept.count >= 2 ? Kept : Points
    }

    /// Douglas-Peucker on an open line: keeps its ends, and any point farther than `Tolerance` from the line between them.
    private static func Reduce(_ Points: [Point], _ Tolerance: Double) -> [Point]
    {
        guard Points.count > 2 else
        {
            return Points
        }
        var Keep = [Bool](repeating: false, count: Points.count)
        Keep[0] = true
        Keep[Points.count - 1] = true
        var Spans = [(0, Points.count - 1)]
        while let (First, Last) = Spans.popLast()
        {
            guard Last - First > 1 else
            {
                continue
            }
            var Farthest = First
            var Most = 0.0
            for Index in First + 1 ..< Last
            {
                let Away = FromLine(Points[Index], Points[First], Points[Last])
                if Away > Most
                {
                    Most = Away
                    Farthest = Index
                }
            }
            if Most > Tolerance
            {
                Keep[Farthest] = true
                Spans.append((First, Farthest))
                Spans.append((Farthest, Last))
            }
        }
        return Points.indices.filter{Keep[$0]}.map{Points[$0]}
    }

    private static func Distance(_ A: Point, _ B: Point) -> Double
    {
        ((A.X - B.X) * (A.X - B.X) + (A.Y - B.Y) * (A.Y - B.Y)).squareRoot()
    }

    /// How far a point is from the line through two others (or from the first, if they are the same point).
    private static func FromLine(_ P: Point, _ A: Point, _ B: Point) -> Double
    {
        let Length = Distance(A, B)
        guard Length > 0 else
        {
            return Distance(P, A)
        }
        return abs((B.X - A.X) * (A.Y - P.Y) - (A.X - P.X) * (B.Y - A.Y)) / Length
    }

    // MARK: Writing

    /// How sharply a line must turn at a point for the point to stay a corner when drawn with curves, in radians (60 degrees).
    static let CornerAngle = Double.pi / 3

    /// An outline as SVG path data: straight lines, or a smooth curve through its points (Catmull-Rom, as cubic Béziers). Corners
    /// sharper than `CornerAngle` stay sharp, so a square stays square while a traced circle is smooth.
    static func PathData(_ Line: Outline, Curves: Bool) -> String
    {
        let Points = Line.Points
        guard let First = Points.first, Points.count >= 2 else
        {
            return ""
        }
        var Text = "M\(Number(First.X)) \(Number(First.Y))"
        if Curves && Points.count >= 3
        {
            let Count = Points.count
            let Segments = Line.Closed ? Count : Count - 1
            func At(_ Index: Int) -> Point
            {
                Line.Closed ? Points[(Index % Count + Count) % Count] : Points[min(max(Index, 0), Count - 1)]
            }
            /// True if the line turns sharply at a point, or the point is an end of an open line.
            func IsCorner(_ Index: Int) -> Bool
            {
                if !Line.Closed && (Index <= 0 || Index >= Count - 1)
                {
                    return true
                }
                let Before = At(Index - 1)
                let Here = At(Index)
                let After = At(Index + 1)
                let In = atan2(Here.Y - Before.Y, Here.X - Before.X)
                let Out = atan2(After.Y - Here.Y, After.X - Here.X)
                var Turn = abs(Out - In)
                if Turn > Double.pi
                {
                    Turn = 2 * Double.pi - Turn
                }
                return Turn > CornerAngle
            }
            for Index in 0 ..< Segments
            {
                let P0 = At(Index - 1)
                let P1 = At(Index)
                let P2 = At(Index + 1)
                let P3 = At(Index + 2)
                // At a corner the curve leaves straight toward the next point, so the corner stays sharp.
                let C1 = IsCorner(Index)
                    ? Point(X: P1.X + (P2.X - P1.X) / 3, Y: P1.Y + (P2.Y - P1.Y) / 3)
                    : Point(X: P1.X + (P2.X - P0.X) / 6, Y: P1.Y + (P2.Y - P0.Y) / 6)
                let C2 = IsCorner(Index + 1)
                    ? Point(X: P2.X - (P2.X - P1.X) / 3, Y: P2.Y - (P2.Y - P1.Y) / 3)
                    : Point(X: P2.X - (P3.X - P1.X) / 6, Y: P2.Y - (P3.Y - P1.Y) / 6)
                Text += "C\(Number(C1.X)) \(Number(C1.Y)) \(Number(C2.X)) \(Number(C2.Y)) \(Number(P2.X)) \(Number(P2.Y))"
            }
        }
        else
        {
            for Point in Points.dropFirst()
            {
                Text += "L\(Number(Point.X)) \(Number(Point.Y))"
            }
        }
        if Line.Closed
        {
            Text += "Z"
        }
        return Text
    }

    /// A number for SVG: at most one decimal, and none if it is whole.
    static func Number(_ Value: Double) -> String
    {
        let Rounded = (Value * 10).rounded() / 10
        if Rounded == Rounded.rounded()
        {
            return String(Int(Rounded))
        }
        return "\(Rounded)"
    }
}
