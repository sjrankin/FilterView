//
//  CGRect+AspectFit.swift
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

import CoreGraphics

nonisolated extension CGRect
{
    /// The largest rectangle with a picture's shape that fits in a space, centered in it.
    static func AspectFit(_ Picture: CGSize, Inside Space: CGSize) -> CGRect
    {
        guard Picture.width > 0 && Picture.height > 0 else
        {
            return .zero
        }
        let Scale = min(Space.width / Picture.width, Space.height / Picture.height)
        let Size = CGSize(width: Picture.width * Scale, height: Picture.height * Scale)
        return CGRect(x: (Space.width - Size.width) / 2, y: (Space.height - Size.height) / 2, width: Size.width, height: Size.height)
    }
}
