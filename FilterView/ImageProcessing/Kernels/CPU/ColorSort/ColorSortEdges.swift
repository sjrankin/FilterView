//
//  ColorSortEdges.swift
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

/// What a color sort does with the strips at the right and bottom that are too small to make a whole block or line.
nonisolated enum ColorSortEdges: String, Sendable
{
    /// Leaves them as they were.
    case Leave = "LEAVE"
    /// Cuts them off, so the image gets smaller.
    case Crop = "CROP"
    /// Turns them gray.
    case Grayscale = "GRAYSCALE"
}
