//
//  ImageLayer.swift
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

/// One image the Combine Images filter lays over the image being filtered, and how it is combined with what is under it.
nonisolated struct ImageLayer: Codable, Hashable, Identifiable, Sendable
{
    /// Tells layers apart in lists, also two layers of the same file.
    var id = UUID()
    /// The image.
    var Image: ChosenImage
    /// How it is combined with the layers under it: the raw value of a `MergeModes`.
    var Mode: String = MergeModes.SourceOver.rawValue
    /// How much of the combined result shows, 0 to 1. Below 1 it fades toward the layers under it.
    var Amount: Double = 1

    /// The combining mode, `Over` if the saved one is not known.
    var MergeMode: MergeModes
    {
        MergeModes(rawValue: Mode) ?? .SourceOver
    }

    /// A list of layers as an option value (JSON text). Empty for no layers.
    static func Value(_ Layers: [ImageLayer]) -> String
    {
        guard !Layers.isEmpty,
              let Data = try? JSONEncoder().encode(Layers) else
        {
            return ""
        }
        return String(decoding: Data, as: UTF8.self)
    }

    /// Reads an option value made by `Value`.
    /// - Returns: The layers, bottom first. Empty if the value is empty or not a list of layers.
    static func Read(_ Value: String) -> [ImageLayer]
    {
        guard !Value.isEmpty,
              let Layers = try? JSONDecoder().decode([ImageLayer].self, from: Data(Value.utf8)) else
        {
            return []
        }
        return Layers
    }
}
