//
//  ReliefVertex.swift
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

/// One corner of a shape. Laid out as `ReliefVertex` in `ReliefShaders.metal`.
nonisolated struct ReliefVertex: Sendable
{
    /// Position in a cell of side 1 centered on the origin. +Z faces the camera. For the wireframes, x and y say which neighboring
    /// cell the corner belongs to, and the fourth value is how far to lift it, as a share of a cell.
    var Position: SIMD4<Float>
    /// Direction the surface faces. The fourth value is 0 for a lit surface; otherwise the surface is not lit, and its color is
    /// multiplied by the value.
    var Normal: SIMD4<Float>
}
