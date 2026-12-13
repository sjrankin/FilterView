//
//  CombineFilterTests.swift
//  FilterViewTests
//
//  Created by Claude/Stuart Rankin on 12/1/26.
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
import ImageIO
import UniformTypeIdentifiers
@testable import FilterView

/// The Combine group: Combine Images and Combine Channels, and the image options they use.
@MainActor
struct CombineFilterTests
{
    /// An image of one opaque color, as 0 to 255 levels.
    private func Solid(_ Red: UInt8, _ Green: UInt8, _ Blue: UInt8, Width: Int = 4, Height: Int = 4) -> CGImage
    {
        var Pixels = [UInt8]()
        for _ in 0 ..< Width * Height
        {
            Pixels.append(contentsOf: [Red, Green, Blue, 255])
        }
        return PixelBuffer.Image(Pixels, Width: Width, Height: Height)!
    }

    /// The red, green, blue and alpha of one pixel, counted from the top left.
    private func Pixel(_ Image: CGImage, _ X: Int, _ Y: Int) -> [UInt8]
    {
        let Pixels = PixelBuffer.Bytes(Image, Width: Image.width, Height: Image.height)!
        let At = (Y * Image.width + X) * 4
        return Array(Pixels[At ..< At + 4])
    }

    /// True if each level is within 2 of the expected one (Core Image color handling can move a level or so).
    private func Near(_ Found: [UInt8], _ Wanted: [UInt8]) -> Bool
    {
        zip(Found, Wanted).allSatisfy{abs(Int($0) - Int($1)) <= 2}
    }

    // MARK: - Combine Images

    @Test func TheCanvasIsTheWidestAndTallest()
    {
        let Size = CombineImages.CanvasSize([Solid(0, 0, 0, Width: 10, Height: 2), Solid(0, 0, 0, Width: 4, Height: 8)])
        #expect(Size == CGSize(width: 10, height: 8))
    }

    @Test func ImagesAreCenteredOnWholePixels()
    {
        let At = CombineImages.Centered(Solid(0, 0, 0, Width: 3, Height: 3), On: CGSize(width: 10, height: 8))
        #expect(At == CGPoint(x: 3, y: 2))
    }

    @Test func ASmallerImageIsCenteredOverALargerOne() throws
    {
        let Bottom = Solid(255, 0, 0, Width: 6, Height: 6)
        let Top = CombineImages.Layer(Image: Solid(0, 0, 255, Width: 2, Height: 2), Mode: .SourceOver, Amount: 1)
        let Made = try CombineImages.Combine(Bottom, [Top])
        #expect(Made.width == 6 && Made.height == 6)
        #expect(Near(Pixel(Made, 0, 0), [255, 0, 0, 255]))
        #expect(Near(Pixel(Made, 2, 2), [0, 0, 255, 255]))
        #expect(Near(Pixel(Made, 3, 3), [0, 0, 255, 255]))
        #expect(Near(Pixel(Made, 4, 4), [255, 0, 0, 255]))
    }

    @Test func ALargerImageGrowsTheCanvasAndTheBottomIsCentered() throws
    {
        let Bottom = Solid(255, 0, 0, Width: 2, Height: 2)
        let Top = CombineImages.Layer(Image: Solid(0, 255, 0, Width: 6, Height: 4), Mode: .Multiply, Amount: 1)
        let Made = try CombineImages.Combine(Bottom, [Top])
        #expect(Made.width == 6 && Made.height == 4)
        // Red times green is black where they overlap; elsewhere only the green is there.
        #expect(Near(Pixel(Made, 2, 1), [0, 0, 0, 255]))
        #expect(Near(Pixel(Made, 0, 0), [0, 255, 0, 255]))
    }

    @Test func EachImageHasItsOwnMode() throws
    {
        let Bottom = Solid(100, 100, 100)
        let Add = CombineImages.Layer(Image: Solid(50, 50, 50), Mode: .Add, Amount: 1)
        let Lighten = CombineImages.Layer(Image: Solid(255, 255, 255), Mode: .Lighten, Amount: 1)
        let Difference = CombineImages.Layer(Image: Solid(255, 255, 255), Mode: .Difference, Amount: 1)
        // Core Image blends in linear light, so exact levels are not simple to work out; but lightening with white is white, the
        // difference from white is not, and the order the layers are laid down in matters.
        let Added = Pixel(try CombineImages.Combine(Bottom, [Add]), 1, 1)[0]
        #expect(Added > 100)
        #expect(Pixel(try CombineImages.Combine(Bottom, [Add, Lighten]), 1, 1)[0] == 255)
        let AddThenDifference = Pixel(try CombineImages.Combine(Bottom, [Add, Difference]), 1, 1)[0]
        #expect(AddThenDifference < 250)
        let DifferenceThenAdd = Pixel(try CombineImages.Combine(Bottom, [Difference, Add]), 1, 1)[0]
        #expect(AddThenDifference != DifferenceThenAdd)
    }

    @Test func AnAmountBelowOneFadesTowardWhatIsUnder() throws
    {
        let Bottom = Solid(0, 0, 0)
        let Full = Pixel(try CombineImages.Combine(Bottom, [.init(Image: Solid(255, 255, 255), Mode: .SourceOver, Amount: 1)]), 0, 0)[0]
        let Half = Pixel(try CombineImages.Combine(Bottom, [.init(Image: Solid(255, 255, 255), Mode: .SourceOver, Amount: 0.5)]), 0, 0)[0]
        #expect(Full == 255)
        #expect(Half > 20 && Half < 235)
    }

    @Test func NoLayersLeavesTheImageAlone() async throws
    {
        let Source = Solid(10, 20, 30)
        let Made = try await CombineImages().ProcessImage(Source, ["LAYERS": ""])
        #expect(Made === Source)
    }

    @Test func LayersSurviveTheirOptionValue()
    {
        let Layers = [ImageLayer(Image: ChosenImage(Name: "a.png", Bookmark: Data([1, 2, 3])), Mode: MergeModes.Screen.rawValue, Amount: 0.5),
                      ImageLayer(Image: ChosenImage(Name: "b.png", Bookmark: Data([4])))]
        let Read = ImageLayer.Read(ImageLayer.Value(Layers))
        #expect(Read == Layers)
        #expect(Read[1].MergeMode == .SourceOver)
        #expect(ImageLayer.Read("").isEmpty)
        #expect(ImageLayer.Read("not json").isEmpty)
    }

    @Test func LayersMoveAndChange()
    {
        let A = ImageLayer(Image: ChosenImage(Name: "a", Bookmark: Data([1])))
        let B = ImageLayer(Image: ChosenImage(Name: "b", Bookmark: Data([2])))
        #expect(ImageLayerEdits.MoveUp.Applied(to: [A, B], At: 0) == [B, A])
        #expect(ImageLayerEdits.MoveUp.Applied(to: [A, B], At: 1) == [A, B])
        #expect(ImageLayerEdits.MoveDown.Applied(to: [A, B], At: 1) == [B, A])
        #expect(ImageLayerEdits.MoveDown.Applied(to: [A, B], At: 0) == [A, B])
        #expect(ImageLayerEdits.Remove.Applied(to: [A, B], At: 0) == [B])
        #expect(ImageLayerEdits.Mode(.Darken).Applied(to: [A, B], At: 1)[1].MergeMode == .Darken)
        #expect(ImageLayerEdits.Amount(2).Applied(to: [A, B], At: 0)[0].Amount == 1)
        #expect(ImageLayerEdits.Remove.Applied(to: [A, B], At: 5) == [A, B])
    }

    // MARK: - Combine Channels

    @Test func GrayIsTheLuminance()
    {
        // Pure green is 0.7152 of white.
        let Gray = CombineChannels.Gray([0, 255, 0, 255, 255, 255, 255, 255], Backing: 0)
        #expect(Gray == [182, 255])
    }

    @Test func SeeThroughIsBlackForLightAndWhiteForInk()
    {
        let Clear: [UInt8] = [0, 0, 0, 0]
        #expect(CombineChannels.Gray(Clear, Backing: 0) == [0])
        #expect(CombineChannels.Gray(Clear, Backing: 255) == [255])
    }

    @Test func RGBTakesEachChannelFromItsImage() throws
    {
        let Channels = [CombineChannels.Channel(Name: "R", Image: Solid(200, 200, 200)),
                        CombineChannels.Channel(Name: "G", Image: Solid(100, 100, 100)),
                        CombineChannels.Channel(Name: "B", Image: Solid(0, 0, 0))]
        let Made = try CombineChannels.Combine(Channels, Model: .RGB)
        #expect(Pixel(Made, 0, 0) == [200, 100, 0, 255])
    }

    @Test func AColorChannelImageIsReadAsGray() throws
    {
        // The red channel comes from a pure blue image, whose gray is 0.0722 of white.
        let Channels = [CombineChannels.Channel(Name: "R", Image: Solid(0, 0, 255)),
                        CombineChannels.Channel(Name: "G", Image: Solid(0, 0, 0)),
                        CombineChannels.Channel(Name: "B", Image: Solid(0, 0, 0))]
        let Made = try CombineChannels.Combine(Channels, Model: .RGB)
        #expect(Pixel(Made, 0, 0) == [18, 0, 0, 255])
    }

    @Test func CMYKInkMakesColors() throws
    {
        let NoInk = Solid(255, 255, 255)
        let FullInk = Solid(0, 0, 0)
        // Full cyan only: red is taken away, green and blue are left.
        let Cyan = try CombineChannels.Combine([.init(Name: "C", Image: FullInk), .init(Name: "M", Image: NoInk),
                                                .init(Name: "Y", Image: NoInk), .init(Name: "K", Image: NoInk)], Model: .CMYK)
        #expect(Pixel(Cyan, 0, 0) == [0, 255, 255, 255])
        // Full black takes everything away.
        let Black = try CombineChannels.Combine([.init(Name: "C", Image: NoInk), .init(Name: "M", Image: NoInk),
                                                 .init(Name: "Y", Image: NoInk), .init(Name: "K", Image: FullInk)], Model: .CMYK)
        #expect(Pixel(Black, 0, 0) == [0, 0, 0, 255])
        // Half black halves the light.
        let Gray = try CombineChannels.Combine([.init(Name: "C", Image: NoInk), .init(Name: "M", Image: NoInk),
                                                .init(Name: "Y", Image: NoInk), .init(Name: "K", Image: Solid(128, 128, 128))], Model: .CMYK)
        #expect(Pixel(Gray, 0, 0) == [128, 128, 128, 255])
    }

    @Test func ChannelImagesMustBeTheSameSize()
    {
        let Channels = [CombineChannels.Channel(Name: "R", Image: Solid(1, 1, 1, Width: 4, Height: 4)),
                        CombineChannels.Channel(Name: "G", Image: Solid(1, 1, 1, Width: 5, Height: 4)),
                        CombineChannels.Channel(Name: "B", Image: Solid(1, 1, 1, Width: 4, Height: 4))]
        #expect(throws: FilterException.self)
        {
            try CombineChannels.Combine(Channels, Model: .RGB)
        }
    }

    @Test func ChannelsNeedOneImageEach()
    {
        #expect(throws: FilterException.self)
        {
            try CombineChannels.Combine([.init(Name: "R", Image: Solid(1, 1, 1))], Model: .CMYK)
        }
    }

    @Test func ChannelsWithNoImageUseTheImageBeingFiltered() async throws
    {
        let Source = Solid(90, 90, 90)
        let Made = try await CombineChannels().ProcessImage(Source, ["MODEL": "RGB"])
        #expect(Pixel(Made, 0, 0) == [90, 90, 90, 255])
    }

    // MARK: - Chosen images

    @Test func AChosenFileIsReadBackAndLeftUnchanged() async throws
    {
        let Folder = try TestSupport.MakeFolder()
        let File = Folder.appending(path: "blue.png")
        let Destination = try #require(CGImageDestinationCreateWithURL(File as CFURL, UTType.png.identifier as CFString, 1, nil))
        CGImageDestinationAddImage(Destination, Solid(0, 0, 255, Width: 3, Height: 2), nil)
        #expect(CGImageDestinationFinalize(Destination))
        let Before = try Data(contentsOf: File)

        let Chosen = try ChosenImage(File: File)
        #expect(Chosen.Name == "blue.png")
        #expect(ChosenImage.Read(Chosen.Value) == Chosen)
        let Loaded = try ChosenImageCache(Limit: 2).Image(Chosen)
        #expect(Loaded.width == 3 && Loaded.height == 2)

        // Used as the blue channel, with the image being filtered for red and green.
        let Made = try await CombineChannels().ProcessImage(Solid(0, 0, 0, Width: 3, Height: 2), ["BLUE": Chosen.Value])
        #expect(Pixel(Made, 0, 0) == [0, 0, 18, 255])
        #expect(try Data(contentsOf: File) == Before)
    }

    @Test func TheCombineFiltersAreInTheTree() throws
    {
        let Tree = try #require(FilterTreeLoader.Current)
        let Filters = Tree.Leaves().compactMap(\.Filter)
        #expect(Filters.contains(CombineImages.FilterName))
        #expect(Filters.contains(CombineChannels.FilterName))
        #expect(FilterTreeLoader.MissingFilters(in: Tree, Server: FilterServer()).isEmpty)
    }
}
