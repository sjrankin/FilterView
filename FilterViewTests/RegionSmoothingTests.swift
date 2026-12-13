//
//  RegionSmoothingTests.swift
//  FilterViewTests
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

import Testing
import Foundation
import CoreGraphics
@testable import FilterView

struct RegionSmoothingTests
{
    private static let Red: [UInt8] = [220, 30, 30, 255]
    private static let Blue: [UInt8] = [30, 30, 220, 255]

    /// An image painted by a function that says which color each pixel is.
    private func Paint(Width: Int, Height: Int, _ Color: (Int, Int) -> [UInt8]) -> CGImage
    {
        var Pixels = [UInt8]()
        for Y in 0 ..< Height
        {
            for X in 0 ..< Width
            {
                Pixels.append(contentsOf: Color(X, Y))
            }
        }
        return PixelBuffer.Image(Pixels, Width: Width, Height: Height)!
    }

    private func Colors(_ Image: CGImage) -> [[UInt8]]
    {
        let Pixels = PixelBuffer.Bytes(Image, Width: Image.width, Height: Image.height)!
        return stride(from: 0, to: Pixels.count, by: 4).map{Array(Pixels[$0 ..< $0 + 4])}
    }

    private func Run(_ Image: CGImage, _ Options: [String: Any]) async throws -> [[UInt8]]
    {
        let Result = try await RegionSmoothing().ProcessImage(Image, Options)
        #expect(Result.width == Image.width && Result.height == Image.height)
        return Colors(Result)
    }

    /// How many pixels differ in color from the pixel to their right or below: the length of the region outlines.
    private func OutlineLength(_ Colors: [[UInt8]], Width: Int, Height: Int) -> Int
    {
        var Count = 0
        for Y in 0 ..< Height
        {
            for X in 0 ..< Width
            {
                if X + 1 < Width && Colors[Y * Width + X] != Colors[Y * Width + X + 1] { Count += 1 }
                if Y + 1 < Height && Colors[Y * Width + X] != Colors[(Y + 1) * Width + X] { Count += 1 }
            }
        }
        return Count
    }

    @Test func SpecksGoAndRegionsKeepTheirColors() async throws
    {
        // Red on the left, blue on the right, with blue specks in the red and a red speck in the blue.
        let Image = Paint(Width: 60, Height: 40)
        {
            X, Y in
            if (10 ... 11).contains(X) && (10 ... 11).contains(Y) { return Self.Blue }
            if (20 ... 21).contains(X) && (25 ... 26).contains(Y) { return Self.Blue }
            if (45 ... 46).contains(X) && (18 ... 19).contains(Y) { return Self.Red }
            return X < 30 ? Self.Red : Self.Blue
        }
        let Smoothed = try await Run(Image, ["AMOUNT": "6"])
        #expect(Set(Smoothed) == Set([Self.Red, Self.Blue]), "only the colors that were there")
        #expect(Smoothed[10 * 60 + 10] == Self.Red && Smoothed[25 * 60 + 20] == Self.Red, "blue specks in the red are gone")
        #expect(Smoothed[18 * 60 + 45] == Self.Blue, "the red speck in the blue is gone")
        #expect(Smoothed[20 * 60 + 5] == Self.Red && Smoothed[20 * 60 + 55] == Self.Blue, "the regions stay where they were")
    }

    @Test func StairStepsBecomeASmoothEdge() async throws
    {
        // A diagonal edge drawn in steps 4 pixels wide and 4 high.
        let Width = 64
        let Height = 64
        let Image = Paint(Width: Width, Height: Height)
        {
            X, Y in
            (X / 4) * 4 + 4 <= (Y / 4) * 4 + 4 ? Self.Red : Self.Blue
        }
        // How far the edge strays from a straight diagonal: in each column, the first red row against the best straight line.
        func Wander(_ Colors: [[UInt8]]) -> Double
        {
            let Edge = (8 ..< Width - 8).map{X in Double((0 ..< Height).first{Colors[$0 * Width + X] == Self.Red} ?? Height)}
            let Offset = zip(8 ..< Width - 8, Edge).map{$1 - Double($0)}.reduce(0, +) / Double(Edge.count)
            return zip(8 ..< Width - 8, Edge).map{abs($1 - Double($0) - Offset)}.max() ?? 0
        }
        let Smoothed = try await Run(Image, ["AMOUNT": "8"])
        let Before = Wander(Colors(Image))
        let After = Wander(Smoothed)
        print("edge strays from the diagonal by up to \(Before) pixels before, \(After) after")
        #expect(After < Before / 2, "the steps are smoothed toward a straight edge")
        // Still split along the diagonal: the far corners keep their colors.
        #expect(Smoothed[(Height - 1) * Width] == Self.Red && Smoothed[Width - 1] == Self.Blue)
        // About as much of each color as before.
        let RedBefore = Colors(Image).filter{$0 == Self.Red}.count
        let RedAfter = Smoothed.filter{$0 == Self.Red}.count
        #expect(abs(RedAfter - RedBefore) < RedBefore / 10)
    }

    @Test func ANotchInAStraightEdgeFillsIn() async throws
    {
        // Red above row 20, blue below, with a blue notch 3 wide and 3 deep cut up into the red.
        let Image = Paint(Width: 40, Height: 40)
        {
            X, Y in
            if (18 ... 20).contains(X) && (17 ... 19).contains(Y) { return Self.Blue }
            return Y < 20 ? Self.Red : Self.Blue
        }
        let Smoothed = try await Run(Image, ["AMOUNT": "8"])
        #expect(Smoothed[17 * 40 + 19] == Self.Red, "the notch has filled in")
        #expect(Smoothed[10 * 40 + 5] == Self.Red && Smoothed[30 * 40 + 5] == Self.Blue)
    }

    /// One row across a straight boundary, red on the left and blue on the right, after smoothing with soft edges.
    private func SoftRow(Softness: String) async throws -> [[UInt8]]
    {
        let Image = Paint(Width: 60, Height: 20) { X, _ in X < 30 ? Self.Red : Self.Blue }
        let Smoothed = try await Run(Image, ["AMOUNT": "6", "SOFT": "true", "SOFTNESS": Softness])
        return Array(Smoothed[10 * 60 ..< 11 * 60])
    }

    @Test func SoftEdgesBlendOnlyAtTheBoundary() async throws
    {
        let Row = try await SoftRow(Softness: "2")
        let Blended = Row.indices.filter{Row[$0] != Self.Red && Row[$0] != Self.Blue}
        print("blended columns: \(Blended), colors \(Blended.map{Row[$0]})")
        #expect(!Blended.isEmpty, "the edge is softened")
        #expect(Blended.allSatisfy{(26 ... 33).contains($0)}, "only next to the boundary")
        #expect(Row[5] == Self.Red && Row[55] == Self.Blue, "the insides keep their exact colors")
        // From red to blue in order: red falls and blue rises across the edge.
        let Reds = Row[24 ... 35].map{Int($0[0])}
        let Blues = Row[24 ... 35].map{Int($0[2])}
        #expect(zip(Reds, Reds.dropFirst()).allSatisfy{$0 >= $1} && zip(Blues, Blues.dropFirst()).allSatisfy{$0 <= $1})
        #expect(Row.allSatisfy{$0[3] == 255}, "opaque stays opaque")
    }

    @Test func MoreSoftnessMakesAWiderBlend() async throws
    {
        func Width(_ Row: [[UInt8]]) -> Int
        {
            Row.filter{$0 != Self.Red && $0 != Self.Blue}.count
        }
        let Narrow = Width(try await SoftRow(Softness: "1"))
        let Wide = Width(try await SoftRow(Softness: "6"))
        print("blend \(Narrow) pixels wide at 1, \(Wide) at 6")
        #expect(Wide > Narrow)
    }

    @Test func HardEdgesUseOnlyTheRegionsColors() async throws
    {
        let Image = Paint(Width: 60, Height: 20) { X, Y in X + Y / 3 < 30 ? Self.Red : Self.Blue }
        let Smoothed = try await Run(Image, ["AMOUNT": "6", "SOFT": "false"])
        #expect(Set(Smoothed) == Set([Self.Red, Self.Blue]))
    }

    @Test @MainActor func IsAnAccelerateFilterInTheAccelerateBranch() throws
    {
        let Root = try FilterTreeLoader.Load(Resource: "FilterTree")
        let Server = FilterServer()
        #expect(Server.GetFilter(RegionSmoothing.FilterName)?.FilterType == .Accelerate)
        let Branch = Root.Children?.first{$0.Name == "Accelerate"}
        #expect(Branch?.Leaves().contains{$0.Filter == RegionSmoothing.FilterName} == true)
        #expect(Root.Children?.first{$0.Name == "CPU"}?.Leaves().contains{$0.Filter == RegionSmoothing.FilterName} == false)
        #expect(Server.GetFilterList().contains(RegionSmoothing.FilterName))
    }

    @Test func OneColorIsLeftAlone() async throws
    {
        let Image = Paint(Width: 8, Height: 8) { _, _ in Self.Red }
        let Result = try await RegionSmoothing().ProcessImage(Image, [:])
        #expect(Result === Image)
    }

    @Test func TransparentRegionsStayTransparent() async throws
    {
        let Clear: [UInt8] = [0, 0, 0, 0]
        let Image = Paint(Width: 30, Height: 30) { X, _ in X < 15 ? Clear : Self.Red }
        let Smoothed = try await Run(Image, ["AMOUNT": "4"])
        #expect(Smoothed[15 * 30 + 3] == Clear && Smoothed[15 * 30 + 26] == Self.Red)
    }

    @Test func APhotoIsReducedToTheColorsAskedFor() async throws
    {
        // A smooth gradient has far more colors than can be treated as regions.
        let Image = Paint(Width: 80, Height: 60) { X, Y in [UInt8(X * 3), UInt8(Y * 4), UInt8((X + Y) * 2 % 256), 255] }
        let Smoothed = try await Run(Image, ["AMOUNT": "4", "COLORS": "5"])
        let Distinct = Set(Smoothed)
        #expect(Distinct.count >= 2 && Distinct.count <= 5, "\(Distinct.count) colors")
    }

    @Test func MorePassesNeverLengthenTheOutline() async throws
    {
        let Width = 64
        let Height = 64
        let Image = Paint(Width: Width, Height: Height) { X, Y in (X / 4 + Y / 4) % 3 == 0 || X + Y < 40 ? Self.Red : Self.Blue }
        let One = OutlineLength(try await Run(Image, ["AMOUNT": "6", "PASSES": "1"]), Width: Width, Height: Height)
        let Three = OutlineLength(try await Run(Image, ["AMOUNT": "6", "PASSES": "3"]), Width: Width, Height: Height)
        #expect(Three <= One)
    }
}
