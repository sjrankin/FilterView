//
//  DualRegionalConditionalTests.swift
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

@MainActor
struct DualRegionalConditionalTests
{
    /// An opaque 20 x 10 image: the left half is `Left` gray, the right half `Right` gray.
    private func Source(Left: UInt8, Right: UInt8) -> CGImage
    {
        var Pixels = [UInt8]()
        for _ in 0 ..< 10
        {
            for X in 0 ..< 20
            {
                let Level = X < 10 ? Left : Right
                Pixels.append(contentsOf: [Level, Level, Level, 255])
            }
        }
        return PixelBuffer.Image(Pixels, Width: 20, Height: 10)!
    }

    /// The red value and alpha of the pixel at X, Y (row 0 is the top).
    private func Pixel(_ Image: CGImage, _ X: Int, _ Y: Int) -> (Red: UInt8, Green: UInt8, Alpha: UInt8)
    {
        let Data = PixelBuffer.Bytes(Image, Width: 20, Height: 10)!
        let Base = (Y * 20 + X) * 4
        return (Data[Base], Data[Base + 1], Data[Base + 3])
    }

    private func Run(_ Options: [String: Any], Left: UInt8 = 30, Right: UInt8 = 220) async throws -> CGImage
    {
        let Server = FilterServer()
        let Filter = try #require(Server.GetFilter(DualRegionalConditional.FilterName))
        defer { withExtendedLifetime(Server) {} }
        var All: [String: Any] = ["ATTRIBUTE": "BRIGHTNESS", "BANDS": "4", "VALUE": "0.5"]
        All.merge(Options){_, New in New}
        return try await Filter.ProcessImage(Source(Left: Left, Right: Right), All)
    }

    @Test func TheAboveFilterRunsOnBrightRegionsOnly() async throws
    {
        let Result = try await Run(["FILTERABOVE": "Metal Invert", "FILTERBELOW": "NONE"])
        #expect(Pixel(Result, 2, 5).Red == 30)
        #expect(abs(Int(Pixel(Result, 17, 5).Red) - 35) <= 1)
    }

    @Test func TheBelowFilterRunsOnDarkRegionsOnly() async throws
    {
        let Result = try await Run(["FILTERABOVE": "NONE", "FILTERBELOW": "Metal Invert"])
        #expect(abs(Int(Pixel(Result, 2, 5).Red) - 225) <= 1)
        #expect(Pixel(Result, 17, 5).Red == 220)
    }

    @Test func EachSideGetsItsOwnFilter() async throws
    {
        // Above: invert everything. Below: invert only red, so the dark half is no longer gray.
        let Result = try await Run(["FILTERABOVE": "Metal Invert", "FILTERBELOW": "Metal Invert", "BELOW_MODE": "RED"])
        let Dark = Pixel(Result, 2, 5)
        let Bright = Pixel(Result, 17, 5)
        #expect(abs(Int(Dark.Red) - 225) <= 1 && Dark.Green == 30, "only red is inverted below")
        #expect(abs(Int(Bright.Red) - 35) <= 1 && abs(Int(Bright.Green) - 35) <= 1, "everything is inverted above")
    }

    @Test func NoFiltersChangeNothing() async throws
    {
        let Result = try await Run(["FILTERABOVE": "NONE", "FILTERBELOW": "NONE"])
        #expect(PixelBuffer.Bytes(Result, Width: 20, Height: 10) == PixelBuffer.Bytes(Source(Left: 30, Right: 220), Width: 20, Height: 10))
    }

    @Test func ClearWhiteWorksOnEitherSide() async throws
    {
        // Inverting black gives white, which is cleared; the bright half, left as it is, keeps its white.
        let Result = try await Run(["FILTERABOVE": "NONE", "FILTERBELOW": "Metal Invert", "CLEARWHITE": "true"], Left: 0, Right: 255)
        #expect(Pixel(Result, 2, 5).Alpha == 0)
        #expect(Pixel(Result, 17, 5).Red == 255 && Pixel(Result, 17, 5).Alpha == 255)
    }

    @Test func ConditionalOrMissingFiltersThrow() async throws
    {
        for Bad in [DualRegionalConditional.FilterName, RegionalConditional.FilterName, "No Such Filter"]
        {
            await #expect(throws: FilterException.self)
            {
                _ = try await self.Run(["FILTERABOVE": Bad])
            }
        }
    }

    @Test func TreeEntryNamesRealFilters() throws
    {
        let Root = try FilterTreeLoader.Load(Resource: "FilterTree")
        let Server = FilterServer()
        #expect(FilterTreeLoader.MissingFilters(in: Root, Server: Server).isEmpty)
        let Leaf = try #require(Root.Leaves().first{$0.Filter == DualRegionalConditional.FilterName})
        for Key in ["FILTERABOVE", "FILTERBELOW"]
        {
            let Choices = Leaf.Parameters?.first{$0.Key == Key}?.Choices ?? []
            #expect(Choices.contains{$0.Value == DualRegionalConditional.NoFilter})
            for Choice in Choices where Choice.Value != DualRegionalConditional.NoFilter
            {
                #expect(Server.GetFilter(Choice.Value) != nil, "\(Choice.Value)")
            }
        }
        #expect(Server.GetFilter(DualRegionalConditional.FilterName)?.FilterType == .Conditional)
    }
}
