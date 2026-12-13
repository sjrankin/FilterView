//
//  ChannelSwap2.swift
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

/// Rearranges the color channels of an image in any way, in RGB or CMYK, using the `SwapChannels2` Metal kernel.
struct ChannelSwap2: ImageFilter
{
    static let FilterName = "Channel Swap 2"

    var FilterType: ImageFilterTypes
    {
        .Metal
    }

    /// Option keys for the source of each output channel, in channel order.
    static let RGBKeys = ["RED", "GREEN", "BLUE"]
    static let CMYKKeys = ["CYAN", "MAGENTA", "YELLOW", "BLACK"]

    /// Takes each output channel from the chosen input channel. A channel may be used more than once.
    /// - Parameter Input: The image to process.
    /// - Parameter Options: Missing or unreadable values leave a channel as it is.
    ///   - "MODE": `RGB` (default) or `CMYK`.
    ///   - "RED", "GREEN", "BLUE": In RGB mode, the channel each output channel is taken from: `RED`, `GREEN`, or `BLUE`.
    ///   - "CYAN", "MAGENTA", "YELLOW", "BLACK": In CMYK mode, the same: `CYAN`, `MAGENTA`, `YELLOW`, or `BLACK`.
    /// - Returns: Processed image, the same size, with the same alpha.
    /// - Throws: Throws exceptions on error.
    func ProcessImage(_ Input: CGImage, _ Options: [String: Any]?) async throws -> CGImage
    {
        let IsCMYK = FilterOptionValues.Text(Options, "MODE", Default: "RGB") == "CMYK"
        let Keys = IsCMYK ? Self.CMYKKeys : Self.RGBKeys
        var Sources: [Float] = Keys.enumerated().map
        {
            Index, Key in
            Float(Keys.firstIndex(of: FilterOptionValues.Text(Options, Key, Default: Key)) ?? Index)
        }
        if !IsCMYK
        {
            // The kernel always reads four values.
            Sources.append(0)
        }
        return try await MetalProcessor.Shared.Run(Kernel: "SwapChannels2", On: Input, Parameters: [IsCMYK ? 1 : 0] + Sources)
    }
}
