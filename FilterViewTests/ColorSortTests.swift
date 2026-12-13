//
//  ColorSortTests.swift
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

import Foundation
import CoreGraphics
import Testing
@testable import FilterView

struct ColorSortTests
{
    private let Red: [UInt8] = [255, 0, 0, 255]
    private let Green: [UInt8] = [0, 255, 0, 255]
    private let Blue: [UInt8] = [0, 0, 255, 255]
    private let Gray: [UInt8] = [128, 128, 128, 255]

    @Test func PixelsSortByHueWithGrayFirst() throws
    {
        let Pixels = Blue + Red + Gray + Green
        let Sorter = ColorSorter(Options: ["SORTBY": "HUE"])
        let Result = try Sorter.Sort(Pixels: Pixels, Width: 4, Height: 1, UnitWidth: 1, UnitHeight: 1)
        #expect(Result == Gray + Red + Green + Blue)
    }

    @Test func PixelsSortByBrightnessDescending() throws
    {
        let Pixels = Blue + Red + Green + Gray
        let Sorter = ColorSorter(Options: ["SORTBY": "BRIGHTNESS", "ORDER": "DESCENDING"])
        let Result = try Sorter.Sort(Pixels: Pixels, Width: 2, Height: 2, UnitWidth: 1, UnitHeight: 1)
        #expect(Result == Green + Gray + Red + Blue)
    }

    @Test func BlocksMoveWholeByDominantHueAndLeftoversStay() throws
    {
        // A mostly blue block, then a mostly red block, then one leftover column.
        let Top = Blue + Blue + Red + Red + Gray
        let Bottom = Blue + Green + Red + Blue + Green
        let Sorter = ColorSorter(Options: ["SORTBY": "HUE"])
        let Result = try Sorter.Sort(Pixels: Top + Bottom, Width: 5, Height: 2, UnitWidth: 2, UnitHeight: 2)
        #expect(Result == Red + Red + Blue + Blue + Gray + Red + Blue + Blue + Green + Green)
    }

    @Test(arguments: ["HORIZONTAL", "VERTICAL"])
    func LinesSortInEitherDirection(Orientation: String) async throws
    {
        let Vertical = Orientation == "VERTICAL"
        let Source = try #require(PixelBuffer.Image(Blue + Red, Width: Vertical ? 2 : 1, Height: Vertical ? 1 : 2))
        let Made = try await LineColorSort().ProcessImage(Source, ["ORIENTATION": Orientation])
        #expect(PixelBuffer.Bytes(Made, Width: Made.width, Height: Made.height) == Red + Blue)
    }

    @Test(arguments: ["HORIZONTAL", "VERTICAL"])
    func EveryLineMovesAsOneFullLengthLine(Orientation: String) async throws
    {
        let Vertical = Orientation == "VERTICAL"
        let Width = 60
        let Height = 40
        // Every pixel is different, so a line that was cut into pieces would not match any line of the source.
        var Pixels = [UInt8]()
        for Y in 0 ..< Height
        {
            for X in 0 ..< Width
            {
                Pixels += [UInt8(X * 4), UInt8(Y * 6), UInt8((X * 7 + Y * 11) % 256), 255]
            }
        }
        let Source = try #require(PixelBuffer.Image(Pixels, Width: Width, Height: Height))
        let Made = try await LineColorSort().ProcessImage(Source, ["ORIENTATION": Orientation, "SORTBY": "BRIGHTNESS"])
        let Result = try #require(PixelBuffer.Bytes(Made, Width: Width, Height: Height))
        func Lines(_ Bytes: [UInt8]) -> [[UInt8]]
        {
            (0 ..< (Vertical ? Width : Height)).map
            {
                Line in
                (0 ..< (Vertical ? Height : Width)).flatMap
                {
                    Step in
                    let Offset = (Vertical ? Step * Width + Line : Line * Width + Step) * 4
                    return Bytes[Offset ..< Offset + 4]
                }
            }
        }
        #expect(Result != Pixels)
        #expect(Set(Lines(Result)) == Set(Lines(Pixels)))
    }

    @Test(arguments: [("LEAVE", 5, 3), ("CROP", 4, 2), ("GRAYSCALE", 5, 3)])
    func LeftoverEdges(Edges: String, Width: Int, Height: Int) async throws
    {
        // Blocks of 2 in a 5 by 3 image leave one column and one row over.
        let Source = try #require(PixelBuffer.Image([UInt8](Array(repeating: Red, count: 15).joined()), Width: 5, Height: 3))
        let Made = try await BlockColorSort().ProcessImage(Source, ["SIZE": 2, "EDGES": Edges])
        #expect(Made.width == Width)
        #expect(Made.height == Height)
        let Result = try #require(PixelBuffer.Bytes(Made, Width: Made.width, Height: Made.height))
        // 54 is the Rec. 709 brightness of pure red.
        let Leftover: [UInt8] = Edges == "GRAYSCALE" ? [54, 54, 54, 255] : Red
        for Y in 0 ..< Height
        {
            for X in 0 ..< Width
            {
                let Offset = (Y * Width + X) * 4
                #expect(Array(Result[Offset ..< Offset + 4]) == (X < 4 && Y < 2 ? Red : Leftover))
            }
        }
    }

    @Test func TheTreeOffersTheColorSorts() throws
    {
        let Tree = try #require(FilterTreeLoader.Current)
        let Names = Set(Tree.Leaves().compactMap{$0.Filter})
        #expect(Names.isSuperset(of: [BlockColorSort.FilterName, LineColorSort.FilterName, PixelColorSort.FilterName]))
        #expect(FilterTreeLoader.MissingFilters(in: Tree, Server: FilterServer()).isEmpty)
    }
}
