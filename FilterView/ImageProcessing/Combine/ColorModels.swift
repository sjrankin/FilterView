//
//  ColorModels.swift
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

/// The channels the Combine Channels filter builds a color image from. The raw values are the filter's `MODEL` option.
nonisolated enum ColorModels: String, CaseIterable, Sendable
{
    /// Red, green and blue light: a lighter channel image adds more of its color.
    case RGB
    /// Cyan, magenta, yellow and black ink: a darker channel image puts down more ink, as a printing plate does.
    case CMYK

    /// The option keys of the channel images, in order.
    var Keys: [String]
    {
        switch self
        {
            case .RGB: return ["RED", "GREEN", "BLUE"]
            case .CMYK: return ["CYAN", "MAGENTA", "YELLOW", "BLACK"]
        }
    }

    /// The names of the channels, in the order of `Keys`.
    var ChannelNames: [String]
    {
        switch self
        {
            case .RGB: return ["Red", "Green", "Blue"]
            case .CMYK: return ["Cyan", "Magenta", "Yellow", "Black"]
        }
    }
}
