//
//  ImageLayerEdits.swift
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

/// A change the user makes to one image of the Combine Images filter.
nonisolated enum ImageLayerEdits: Equatable, Sendable
{
    /// Lays it over the image above it.
    case MoveUp
    /// Lays it under the image below it.
    case MoveDown
    /// Takes it out.
    case Remove
    /// Combines it in another way.
    case Mode(MergeModes)
    /// Shows this much of it, 0 to 1.
    case Amount(Double)

    /// The layers with this change made to one of them.
    /// - Parameter Layers: The layers, bottom first.
    /// - Parameter Index: The one to change. If it is not in the list, nothing changes.
    /// - Returns: The changed layers. A move past the top or bottom changes nothing.
    func Applied(to Layers: [ImageLayer], At Index: Int) -> [ImageLayer]
    {
        guard Layers.indices.contains(Index) else
        {
            return Layers
        }
        var Changed = Layers
        switch self
        {
            case .MoveUp:
                if Index + 1 < Changed.count
                {
                    Changed.swapAt(Index, Index + 1)
                }

            case .MoveDown:
                if Index > 0
                {
                    Changed.swapAt(Index, Index - 1)
                }

            case .Remove:
                Changed.remove(at: Index)

            case .Mode(let Mode):
                Changed[Index].Mode = Mode.rawValue

            case .Amount(let Amount):
                Changed[Index].Amount = min(max(Amount, 0), 1)
        }
        return Changed
    }
}
