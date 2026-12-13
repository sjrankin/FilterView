//
//  AccelerateFilterTests.swift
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

/// The filters in the Accelerate branch: blur, bokeh, histogram match, histogram contrast, color and tone, and morphology.
struct AccelerateFilterTests
{
    private static let Black: [UInt8] = [0, 0, 0, 255]
    private static let White: [UInt8] = [255, 255, 255, 255]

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

    /// The pixels of an image, one array of RGBA per pixel, row by row.
    private func Colors(_ Image: CGImage) -> [[UInt8]]
    {
        let Pixels = PixelBuffer.Bytes(Image, Width: Image.width, Height: Image.height)!
        return stride(from: 0, to: Pixels.count, by: 4).map{Array(Pixels[$0 ..< $0 + 4])}
    }

    private func Run(_ Filter: any ImageFilter, _ Image: CGImage, _ Options: [String: Any]) async throws -> [[UInt8]]
    {
        let Result = try await Filter.ProcessImage(Image, Options)
        #expect(Result.width == Image.width && Result.height == Image.height)
        return Colors(Result)
    }

    /// How many pixels are lighter than half.
    private func Lit(_ Colors: [[UInt8]]) -> Int
    {
        Colors.filter{$0[0] > 127}.count
    }

    private func Mean(_ Colors: [[UInt8]], Channel: Int = 0) -> Double
    {
        Double(Colors.map{Int($0[Channel])}.reduce(0, +)) / Double(Colors.count)
    }

    // MARK: The branch

    @Test @MainActor func EveryFilterIsRegisteredAsAccelerateAndListed() throws
    {
        let Server = FilterServer()
        let Root = try FilterTreeLoader.Load(Resource: "FilterTree")
        #expect(FilterTreeLoader.MissingFilters(in: Root, Server: Server).isEmpty)
        let Branch = try #require(Root.Children?.first{$0.Name == "Accelerate"})
        for Name in [AccelerateBlur.FilterName, AccelerateBokeh.FilterName, AccelerateHistogramMatch.FilterName,
                     AccelerateContrast.FilterName, AccelerateColorTone.FilterName, AccelerateMorphology.FilterName,
                     RegionSmoothing.FilterName]
        {
            #expect(Server.GetFilter(Name)?.FilterType == .Accelerate, "\(Name)")
            #expect(Branch.Leaves().contains{$0.Filter == Name}, "\(Name) is in the Accelerate branch")
        }
    }

    // MARK: Blur

    @Test func EachBlurSoftensAnEdgeAndLeavesFlatAreasAlone() async throws
    {
        let Image = Paint(Width: 40, Height: 10) { X, _ in X < 20 ? Self.Black : Self.White }
        for Kind in ["GAUSSIAN", "TENT", "BOX"]
        {
            let Row = Array(try await Run(AccelerateBlur(), Image, ["TYPE": Kind, "RADIUS": "4"])[5 * 40 ..< 6 * 40])
            #expect(Row[2] == Self.Black && Row[37] == Self.White, "\(Kind): far from the edge nothing changes")
            #expect(Row[19][0] > 30 && Row[19][0] < 225 && Row[20][0] > 30 && Row[20][0] < 225, "\(Kind): the edge is soft")
            let Reds = Row.map{$0[0]}
            #expect(zip(Reds, Reds.dropFirst()).allSatisfy{$0 <= $1}, "\(Kind): dark to light without ringing")
            #expect(Row.allSatisfy{$0[3] == 255})
        }
    }

    @Test func ALargerRadiusBlursFurther() async throws
    {
        let Image = Paint(Width: 60, Height: 6) { X, _ in X < 30 ? Self.Black : Self.White }
        func Soft(_ Radius: String) async throws -> Int
        {
            let Row = Array(try await Run(AccelerateBlur(), Image, ["RADIUS": Radius])[3 * 60 ..< 4 * 60])
            return Row.filter{$0[0] > 5 && $0[0] < 250}.count
        }
        #expect(try await Soft("10") > (try await Soft("2")))
    }

    // MARK: Bokeh

    @Test func APointOfLightBecomesTheApertureShape() async throws
    {
        let Image = Paint(Width: 61, Height: 61) { X, Y in X == 30 && Y == 30 ? Self.White : Self.Black }
        let Hexagon = try await Run(AccelerateBokeh(), Image, ["SHAPE": "HEXAGON", "RADIUS": "20"])
        // A hexagon with corners 20.5 pixels out has an area of 3 * sqrt(3) / 2 * r * r.
        let Expected = 3 * 3.0.squareRoot() / 2 * 20.5 * 20.5
        #expect(abs(Double(Lit(Hexagon)) - Expected) < Expected * 0.08, "\(Lit(Hexagon)) lit, about \(Int(Expected)) expected")
        // Out toward a corner it reaches further than out toward the middle of a side.
        #expect(Hexagon[30 * 61 + 30 + 19][0] == 255, "near a corner")
        let Side = (cos(Double.pi / 6) * 19, sin(Double.pi / 6) * 19)
        #expect(Hexagon[(30 + Int(Side.1.rounded())) * 61 + 30 + Int(Side.0.rounded())][0] == 0, "past the middle of a side")
        let Circle = try await Run(AccelerateBokeh(), Image, ["SHAPE": "CIRCLE", "RADIUS": "20"])
        #expect(Lit(Circle) > Lit(Hexagon), "a circle covers more than the hexagon inside it")
    }

    @Test func SofteningBlursTheBokeh() async throws
    {
        let Image = Paint(Width: 41, Height: 41) { X, Y in X == 20 && Y == 20 ? Self.White : Self.Black }
        let Hard = try await Run(AccelerateBokeh(), Image, ["RADIUS": "8"])
        let Soft = try await Run(AccelerateBokeh(), Image, ["RADIUS": "8", "SOFTEN": "1"])
        #expect(Set(Hard.map{$0[0]}).count == 2, "hard bokeh is only black and white")
        #expect(Set(Soft.map{$0[0]}).count > 10, "softened bokeh has gradual edges")
    }

    // MARK: Morphology

    /// A 10 x 10 white square on black, at 15 ... 24, with a black speck in it and a white speck outside it.
    private func Shapes() -> CGImage
    {
        Paint(Width: 40, Height: 40)
        {
            X, Y in
            if X == 19 && Y == 19 { return Self.Black }
            if X == 5 && Y == 5 { return Self.White }
            return (15 ... 24).contains(X) && (15 ... 24).contains(Y) ? Self.White : Self.Black
        }
    }

    @Test func DilateGrowsAndErodeShrinksLightAreas() async throws
    {
        let Grown = try await Run(AccelerateMorphology(), Shapes(), ["OPERATION": "DILATE", "RADIUS": "2"])
        #expect(Grown[13 * 40 + 13][0] == 255 && Grown[12 * 40 + 12][0] == 0, "the square grew by 2")
        let Shrunk = try await Run(AccelerateMorphology(), Shapes(), ["OPERATION": "ERODE", "RADIUS": "2"])
        #expect(Shrunk[16 * 40 + 16][0] == 0, "the edge of the square is eaten away")
        #expect(Shrunk[22 * 40 + 22][0] == 255, "its middle, away from the dark speck, stays")
        #expect(Shrunk[5 * 40 + 5][0] == 0, "the light speck is gone")
        #expect(Grown.allSatisfy{$0[3] == 255} && Shrunk.allSatisfy{$0[3] == 255})
    }

    @Test func OpenRemovesLightSpecksAndCloseFillsDarkOnes() async throws
    {
        let Opened = try await Run(AccelerateMorphology(), Shapes(), ["OPERATION": "OPEN", "RADIUS": "1"])
        #expect(Opened[5 * 40 + 5][0] == 0, "the light speck is gone")
        #expect(Opened[16 * 40 + 16][0] == 255, "the square stays")
        let Closed = try await Run(AccelerateMorphology(), Shapes(), ["OPERATION": "CLOSE", "RADIUS": "1"])
        #expect(Closed[19 * 40 + 19][0] == 255, "the dark speck is filled")
        #expect(Closed[10 * 40 + 10][0] == 0, "the background stays dark")
    }

    @Test func GradientIsTheOutlineAndTopHatTheSmallLightDetail() async throws
    {
        let Outline = try await Run(AccelerateMorphology(), Shapes(), ["OPERATION": "GRADIENT", "RADIUS": "1"])
        #expect(Outline[15 * 40 + 20][0] == 255, "on the edge")
        #expect(Outline[30 * 40 + 30][0] == 0, "away from every edge")
        let TopHat = try await Run(AccelerateMorphology(), Shapes(), ["OPERATION": "TOPHAT", "RADIUS": "1"])
        #expect(TopHat[5 * 40 + 5][0] == 255, "the small light speck is all that shows")
        #expect(TopHat[17 * 40 + 17][0] == 0, "the large square is gone")
        #expect(TopHat.allSatisfy{$0[3] == 255}, "alpha is kept")
    }

    @Test func ACircleGrowsRound() async throws
    {
        let Dot = Paint(Width: 41, Height: 41) { X, Y in X == 20 && Y == 20 ? Self.White : Self.Black }
        let Round = try await Run(AccelerateMorphology(), Dot, ["OPERATION": "DILATE", "SHAPE": "CIRCLE", "RADIUS": "10"])
        let Square = try await Run(AccelerateMorphology(), Dot, ["OPERATION": "DILATE", "SHAPE": "SQUARE", "RADIUS": "10"])
        #expect(Lit(Square) == 21 * 21)
        #expect(abs(Double(Lit(Round)) - Double.pi * 10.5 * 10.5) < 25, "\(Lit(Round)) lit")
        let Eroded = try await Run(AccelerateMorphology(), Paint(Width: 41, Height: 41) { _, _ in Self.White },
                                   ["OPERATION": "ERODE", "SHAPE": "CIRCLE", "RADIUS": "3"])
        #expect(Lit(Eroded) == 41 * 41, "eroding an even image changes nothing, at its edges too")
    }

    // MARK: Histogram contrast

    /// A dull image: a gradient from 100 to 150 across.
    private func Dull() -> CGImage
    {
        Paint(Width: 51, Height: 8) { X, _ in [UInt8(100 + X), UInt8(100 + X), UInt8(100 + X), 255] }
    }

    @Test func EachContrastMethodSpreadsTheTones() async throws
    {
        for Method in ["EQUALIZE", "STRETCH", "ENDSIN"]
        {
            let Result = try await Run(AccelerateContrast(), Dull(), ["METHOD": Method, "LOW": "2", "HIGH": "2"])
            let Reds = Result.map{$0[0]}
            #expect(Reds.min()! < 20 && Reds.max()! > 235, "\(Method): \(Reds.min()!) to \(Reds.max()!)")
            #expect(Result.allSatisfy{$0[3] == 255})
        }
    }

    @Test func ContrastKeepsAlpha() async throws
    {
        let Image = Paint(Width: 20, Height: 4) { X, _ in X < 10 ? [50, 50, 50, 128] : [60, 60, 60, 128] }
        let Result = try await Run(AccelerateContrast(), Image, ["METHOD": "STRETCH"])
        #expect(Result.allSatisfy{abs(Int($0[3]) - 128) <= 1})
    }

    // MARK: Color and tone

    private func Colorful() -> CGImage
    {
        Paint(Width: 16, Height: 16) { X, Y in [UInt8(X * 16), UInt8(Y * 16), 128, 255] }
    }

    @Test func DefaultColorToneChangesNothing() async throws
    {
        let Result = try await Run(AccelerateColorTone(), Colorful(), [:])
        for (Made, Was) in zip(Result, Colors(Colorful()))
        {
            #expect(zip(Made, Was).allSatisfy{abs(Int($0) - Int($1)) <= 1})
        }
    }

    @Test func SaturationZeroIsGrayAndExposureBrightens() async throws
    {
        let Gray = try await Run(AccelerateColorTone(), Colorful(), ["SATURATION": "0"])
        #expect(Gray.allSatisfy{abs(Int($0[0]) - Int($0[1])) <= 1 && abs(Int($0[1]) - Int($0[2])) <= 1})
        let Brighter = try await Run(AccelerateColorTone(), Colorful(), ["EXPOSURE": "1"])
        #expect(Mean(Brighter, Channel: 2) > 250, "one stop doubles 128 to white")
        let Warm = try await Run(AccelerateColorTone(), Colorful(), ["TEMPERATURE": "1"])
        #expect(Mean(Warm, Channel: 0) > Mean(Colors(Colorful()), Channel: 0) && Mean(Warm, Channel: 2) < 128)
    }

    @Test func GammaMovesTheMiddleAndLeavesTheEnds() async throws
    {
        let Ramp = Paint(Width: 256, Height: 1) { X, _ in [UInt8(X), UInt8(X), UInt8(X), 255] }
        let Light = try await Run(AccelerateColorTone(), Ramp, ["GAMMA": "2"])
        #expect(Light[0][0] == 0 && Light[255][0] == 255)
        #expect(Light[128][0] > 170, "the middle is lighter: \(Light[128][0])")
    }

    // MARK: Histogram match

    @Test func AReferenceValueReadsBack() throws
    {
        let Image = Paint(Width: 30, Height: 30) { X, _ in X < 15 ? [200, 40, 40, 255] : [20, 20, 220, 255] }
        let Value = try #require(ReferenceHistogram.Value(Name: "Sunset|Sky.png", Image: Image))
        let Read = try #require(ReferenceHistogram.Read(Value))
        #expect(Read.Name == "Sunset-Sky.png", "a bar in the name cannot break the value")
        #expect(Read.Channels.count == 3 && Read.Channels.allSatisfy{$0.count == 256})
        #expect(Read.Channels[0][200] == 65535 && Read.Channels[0][20] == 65535 && Read.Channels[0][100] == 0)
        #expect(ReferenceHistogram.Read("") == nil && ReferenceHistogram.Read("Name|not base64!") == nil)
    }

    @Test func AnImageTakesOnTheReferenceTones() async throws
    {
        let Dark = Paint(Width: 64, Height: 16) { X, _ in [UInt8(X), UInt8(X), UInt8(X), 255] }
        let Bright = Paint(Width: 64, Height: 16) { X, _ in [UInt8(190 + X), UInt8(190 + X), UInt8(190 + X), 255] }
        let Value = try #require(ReferenceHistogram.Value(Name: "Bright", Image: Bright))
        let Matched = try await Run(AccelerateHistogramMatch(), Dark, ["REFERENCE": Value])
        #expect(abs(Mean(Matched) - Mean(Colors(Bright))) < 6, "mean \(Mean(Matched)) against \(Mean(Colors(Bright)))")
        let Reds = Matched.map{$0[0]}
        #expect(Reds.min()! >= 185, "nothing darker than the reference")
        let Half = try await Run(AccelerateHistogramMatch(), Dark, ["REFERENCE": Value, "STRENGTH": "0.5"])
        #expect(Mean(Half) > Mean(Colors(Dark)) + 40 && Mean(Half) < Mean(Matched) - 40, "half strength is half way")
    }

    @Test func WithoutAReferenceNothingChanges() async throws
    {
        let Image = Paint(Width: 8, Height: 8) { X, _ in [UInt8(X * 30), 0, 0, 255] }
        let Result = try await AccelerateHistogramMatch().ProcessImage(Image, ["REFERENCE": ""])
        #expect(Result === Image)
    }
}
