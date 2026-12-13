//
//  CollapsibleHistogram.swift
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

import SwiftUI

/// The processed image's histogram with a button beside it that slides it closed to the side, and open again.
struct CollapsibleHistogram: View
{
    let Histogram: ColorHistogram

    /// Whether the histogram is open. Remembered between launches.
    @AppStorage("ProcessedHistogramExpanded") private var Expanded = true
    @Environment(\.accessibilityReduceMotion) private var ReduceMotion

    var body: some View
    {
        HStack(spacing: 4)
        {
            // Stays in place while closed, at no width, so it keeps how it was turned and zoomed.
            HistogramView(Histogram: Histogram)
                // A quarter of the width of the image area when open.
                .containerRelativeFrame(.horizontal) { Width, _ in Expanded ? Width * 0.25 : 0 }
                .clipped()
                .allowsHitTesting(Expanded)
                .accessibilityHidden(!Expanded)
            Button
            {
                withAnimation(ReduceMotion ? nil : .easeInOut)
                {
                    Expanded.toggle()
                }
            }
            label:
            {
                Label
                {
                    // Reads from top to bottom.
                    QuarterTurnLayout
                    {
                        Text("Histogram")
                            .rotationEffect(.degrees(90))
                    }
                }
                icon:
                {
                    Image(systemName: Expanded ? "chevron.left" : "chevron.right")
                }
            }
            .labelStyle(.titleAndIcon)
            .fixedSize()
            .buttonStyle(.borderless)
            .help(Expanded ? "Hide the histogram" : "Show the histogram")
            .accessibilityLabel(Expanded ? "Hide Histogram" : "Show Histogram")
        }
    }
}
