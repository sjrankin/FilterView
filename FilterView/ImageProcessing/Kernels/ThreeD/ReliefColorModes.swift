//
//  ReliefColorModes.swift
//  FilterView
//
//  Created by Claude/Stuart Rankin on 12/13/26.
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

/// How the cells are colored. The raw values are what the "COLORMODE" option holds.
nonisolated enum ReliefColorModes: String, CaseIterable, Sendable
{
    case Color = "COLOR"
    case Grayscale = "GRAYSCALE"
    case Posterized = "POSTERIZED"

    /// The number the shader knows the mode by.
    var ShaderCode: Float
    {
        Float(ReliefColorModes.allCases.firstIndex(of: self) ?? 0)
    }
}
