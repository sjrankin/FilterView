//
//  FilterSelection+Viewport.swift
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

extension FilterSelection
{
    /// For a 3D filter, this selection drawing at the size of the area it is shown in. The size is not saved. Other filters are
    /// unchanged, as they make pictures the size of their input.
    func Filling(_ Viewport: ReliefViewportSize?) -> FilterSelection
    {
        guard Filter == Grid3D.FilterName,
              let Viewport else
        {
            return self
        }
        return Updating(Key: "VIEWPORT", Value: Viewport.Limited(To: ReliefViewportSize.Longest).Text)
    }
}
