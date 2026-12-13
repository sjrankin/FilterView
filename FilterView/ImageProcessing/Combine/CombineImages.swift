//
//  CombineImages.swift
//  FilterView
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

import Foundation
import CoreGraphics
import CoreImage

/// Lays other images over the image, one after another, each combined with what is under it by its own mode (Over, Multiply, Screen,
/// Difference and the rest of the pipeline's merge modes). The result is as wide as the widest image and as tall as the tallest, and
/// every image is centered on it, none scaled; where an image does not reach, the canvas is clear.
///
/// The images are chosen in the filter's options and are only read, never changed.
nonisolated struct CombineImages: ImageFilter
{
    nonisolated static let FilterName = "Combine Images"

    var FilterType: ImageFilterTypes
    {
        .Combine
    }

    /// One image to lay over the others, already read.
    struct Layer
    {
        let Image: CGImage
        let Mode: MergeModes
        /// 0 to 1.
        let Amount: Double
    }

    private static let Context = CIContext()

    /// Combines the images.
    /// - Parameter Input: The bottom image.
    /// - Parameter Options:
    ///   - "LAYERS": The images laid over it, bottom first, as made by `ImageLayer.Value`. With none, the image is returned as it is.
    /// - Returns: The combined image.
    /// - Throws: `FilterException` if an image cannot be read or Core Image fails.
    func ProcessImage(_ Input: CGImage, _ Options: [String: Any]?) async throws -> CGImage
    {
        try Task.checkCancellation()
        let Chosen = ImageLayer.Read(FilterOptionValues.Text(Options, "LAYERS", Default: ""))
        guard !Chosen.isEmpty else
        {
            return Input
        }
        var Layers = [Layer]()
        for Item in Chosen
        {
            try Task.checkCancellation()
            Layers.append(Layer(Image: try ChosenImageCache.Shared.Image(Item.Image), Mode: Item.MergeMode,
                                Amount: min(max(Item.Amount, 0), 1)))
        }
        return try Self.Combine(Input, Layers)
    }

    /// The size of the canvas: the widest and the tallest of the images.
    static func CanvasSize(_ Images: [CGImage]) -> CGSize
    {
        CGSize(width: Images.map(\.width).max() ?? 0, height: Images.map(\.height).max() ?? 0)
    }

    /// Where an image goes so that it is centered on the canvas, on whole pixels so it is not resampled.
    static func Centered(_ Image: CGImage, On Canvas: CGSize) -> CGPoint
    {
        CGPoint(x: ((Canvas.width - CGFloat(Image.width)) / 2).rounded(.down),
                y: ((Canvas.height - CGFloat(Image.height)) / 2).rounded(.down))
    }

    /// Combines images.
    /// - Parameter Bottom: The image the others are laid over.
    /// - Parameter Layers: The images laid over it, bottom first.
    /// - Returns: The combined image, the size of `CanvasSize` of all the images.
    /// - Throws: `FilterException` if Core Image fails.
    static func Combine(_ Bottom: CGImage, _ Layers: [Layer]) throws -> CGImage
    {
        let Size = CanvasSize([Bottom] + Layers.map(\.Image))
        let Canvas = CGRect(origin: .zero, size: Size)
        let Clear = CIImage(color: .clear).cropped(to: Canvas)
        var Result = Placed(Bottom, On: Size).composited(over: Clear)
        for Layer in Layers
        {
            let Front = Placed(Layer.Image, On: Size)
            // Mix has no Core Image filter: it is the image itself, faded by its amount. It is laid over what is under it so that
            // outside a smaller image, what is under it is kept.
            var Merged = Front.composited(over: Result)
            if let Name = Layer.Mode.FilterName
            {
                guard let Blender = CIFilter(name: Name) else
                {
                    throw FilterException(Message: "\(FilterName) cannot find \(Name).")
                }
                Blender.setValue(Front, forKey: kCIInputImageKey)
                Blender.setValue(Result, forKey: kCIInputBackgroundImageKey)
                guard let Blended = Blender.outputImage else
                {
                    throw FilterException(Message: "\(Name) failed in \(FilterName).")
                }
                Merged = Blended
            }
            if Layer.Amount < 1,
               let Fade = CIFilter(name: "CIDissolveTransition")
            {
                Fade.setValue(Result, forKey: kCIInputImageKey)
                Fade.setValue(Merged, forKey: kCIInputTargetImageKey)
                Fade.setValue(Layer.Amount, forKey: kCIInputTimeKey)
                Merged = Fade.outputImage ?? Merged
            }
            Result = Merged.cropped(to: Canvas)
        }
        guard let Made = Context.createCGImage(Result, from: Canvas) else
        {
            throw FilterException(Message: "\(FilterName) cannot make the combined image.")
        }
        return Made
    }

    /// An image moved to its centered place on the canvas.
    private static func Placed(_ Image: CGImage, On Canvas: CGSize) -> CIImage
    {
        let At = Centered(Image, On: Canvas)
        return CIImage(cgImage: Image).transformed(by: CGAffineTransform(translationX: At.x, y: At.y))
    }
}
