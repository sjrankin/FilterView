//
//  SVGPreviewPane.swift
//  FilterView
//
//  Created by Claude/Stuart Rankin on 11/27/26.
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

import SwiftUI

/// The SVG being made, drawn on a checkerboard so its transparency shows, with a spinner while it is being made again.
struct SVGPreviewPane: View
{
    /// The SVG drawn. `nil` before the first one is made, or where SVG cannot be drawn.
    let Preview: CGImage?
    /// True while the SVG is being made again.
    let IsWorking: Bool

    var body: some View
    {
        ZStack
        {
            Checkerboard()
            if let Preview
            {
                Image(decorative: Preview, scale: 1)
                    .resizable()
                    .scaledToFit()
                    .opacity(IsWorking ? 0.5 : 1)
            }
            else if !IsWorking
            {
                Text("No preview on this device")
                    .foregroundStyle(.secondary)
            }
            if IsWorking
            {
                ProgressView()
            }
        }
        .clipShape(.rect(cornerRadius: 6))
    }
}
