//
//  CombineChannels.swift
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

/// Makes a color image from one grayscale image per channel: red, green and blue, or cyan, magenta, yellow and black. Each channel
/// image gives the amount of its channel at every pixel. A channel image in color is read as its gray value (its luminance), so any
/// image can be used. The channel images must all be the same size.
///
/// For RGB, a lighter channel image adds more of its color. For CMYK, a darker one puts down more ink, the way a printing plate does,
/// and the inks are then turned into RGB.
///
/// The channel images are chosen in the filter's options and are only read, never changed. A channel with no image chosen uses the
/// image being filtered.
nonisolated struct CombineChannels: ImageFilter
{
    nonisolated static let FilterName = "Combine Channels"

    var FilterType: ImageFilterTypes
    {
        .Combine
    }

    /// One channel's image and its name, used in messages.
    struct Channel
    {
        let Name: String
        let Image: CGImage
    }

    /// Combines the channels.
    /// - Parameter Input: Used for every channel that has no image chosen.
    /// - Parameter Options:
    ///   - "MODEL": `RGB` (the default) or `CMYK`.
    ///   - "RED", "GREEN", "BLUE", or "CYAN", "MAGENTA", "YELLOW", "BLACK": Each channel's image, as made by `ChosenImage.Value`.
    /// - Returns: The color image, opaque, the size of the channel images.
    /// - Throws: `FilterException` if an image cannot be read or the images are not all the same size.
    func ProcessImage(_ Input: CGImage, _ Options: [String: Any]?) async throws -> CGImage
    {
        try Task.checkCancellation()
        let Model = ColorModels(rawValue: FilterOptionValues.Text(Options, "MODEL", Default: "")) ?? .RGB
        var Channels = [Channel]()
        for (Key, Name) in zip(Model.Keys, Model.ChannelNames)
        {
            try Task.checkCancellation()
            if let Chosen = ChosenImage.Read(FilterOptionValues.Text(Options, Key, Default: ""))
            {
                Channels.append(Channel(Name: "\(Name) (“\(Chosen.Name)”)", Image: try ChosenImageCache.Shared.Image(Chosen)))
            }
            else
            {
                Channels.append(Channel(Name: "\(Name) (the image being filtered)", Image: Input))
            }
        }
        return try Self.Combine(Channels, Model: Model)
    }

    /// Combines channel images.
    /// - Parameter Channels: One image for each channel of `Model`, in its order.
    /// - Returns: The color image, opaque.
    /// - Throws: `FilterException` if there are not as many images as channels, or they are not all the same size.
    static func Combine(_ Channels: [Channel], Model: ColorModels) throws -> CGImage
    {
        guard Channels.count == Model.Keys.count, let First = Channels.first else
        {
            throw FilterException(Message: "\(FilterName) needs \(Model.Keys.count) channel images for \(Model.rawValue).")
        }
        let Width = First.Image.width
        let Height = First.Image.height
        if let Odd = Channels.first(where: {$0.Image.width != Width || $0.Image.height != Height})
        {
            throw FilterException(Message: "The channel images must all be the same size. \(First.Name) is \(Width) × \(Height), but "
                                  + "\(Odd.Name) is \(Odd.Image.width) × \(Odd.Image.height).")
        }
        // Where a channel image is see-through, RGB counts it as black (no light) and CMYK as white (no ink, bare paper).
        let Backing: UInt8 = Model == .RGB ? 0 : 255
        var Grays = [[UInt8]]()
        for Channel in Channels
        {
            guard let Pixels = PixelBuffer.Bytes(Channel.Image, Width: Width, Height: Height) else
            {
                throw FilterException(Message: "\(FilterName) cannot read \(Channel.Name).")
            }
            Grays.append(Gray(Pixels, Backing: Backing))
        }
        let Count = Width * Height
        var Output = [UInt8](repeating: 255, count: Count * 4)
        switch Model
        {
            case .RGB:
                for Index in 0 ..< Count
                {
                    Output[Index * 4] = Grays[0][Index]
                    Output[Index * 4 + 1] = Grays[1][Index]
                    Output[Index * 4 + 2] = Grays[2][Index]
                }

            case .CMYK:
                // A channel's gray is how much light its ink lets through (white is no ink), so each RGB channel is the light left
                // after its opposite ink and the black.
                for Index in 0 ..< Count
                {
                    let Black = UInt32(Grays[3][Index])
                    Output[Index * 4] = UInt8((UInt32(Grays[0][Index]) * Black + 127) / 255)
                    Output[Index * 4 + 1] = UInt8((UInt32(Grays[1][Index]) * Black + 127) / 255)
                    Output[Index * 4 + 2] = UInt8((UInt32(Grays[2][Index]) * Black + 127) / 255)
                }
        }
        guard let Made = PixelBuffer.Image(Output, Width: Width, Height: Height) else
        {
            throw FilterException(Message: "\(FilterName) cannot make the color image.")
        }
        return Made
    }

    /// The gray value (Rec. 709 luminance) of every pixel.
    /// - Parameter Pixels: Premultiplied RGBA bytes, as `PixelBuffer.Bytes` makes them.
    /// - Parameter Backing: The level see-through parts are laid over.
    /// - Returns: One byte for each pixel.
    static func Gray(_ Pixels: [UInt8], Backing: UInt8) -> [UInt8]
    {
        let Count = Pixels.count / 4
        var Grays = [UInt8](repeating: 0, count: Count)
        let Under = Float(Backing) / 255
        for Index in 0 ..< Count
        {
            let At = Index * 4
            // Premultiplied, so the color is already laid over black; the backing fills what the alpha leaves.
            let Level = 0.2126 * Float(Pixels[At]) + 0.7152 * Float(Pixels[At + 1]) + 0.0722 * Float(Pixels[At + 2])
                        + Under * Float(255 - Pixels[At + 3])
            Grays[Index] = UInt8(min(max(Level.rounded(), 0), 255))
        }
        return Grays
    }
}
