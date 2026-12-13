//
//  ControlStack.swift
//  FilterView
//
//  Created by Stuart Rankin on 10/29/26.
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

struct ControlStack: View
{
    var FilterTreeData: FilterNode? = nil
    @Binding var Selection: FilterSelection?
    /// Describes where the image being filtered came from. Shown in `OptionView`.
    var SourceName: String = "Built-in"
    /// Name of the current filter, shown in `OptionView`.
    var FilterName: String = "None"
    /// How long the last render took, shown in `OptionView`. `nil` if unknown.
    var RenderTime: Duration? = nil
    /// Size in pixels of the image being filtered, shown in `OptionView`. `nil` if unknown.
    var ImageSize: CGSize? = nil
    /// The original, unfiltered image, shown as a thumbnail in `OptionView`. `nil` if there is none.
    var SourceImage: Image? = nil
    /// The color histogram of the original image, shown in `OptionView`. `nil` if there is none yet.
    var SourceHistogram: ColorHistogram? = nil
    /// The share of the height the filter list gets, 55% to start. Dragging the divider changes it. The list gives up room when the
    /// panel under it needs more to show its contents (see `ControlStackLayout`).
    @State private var ListFraction: CGFloat = 0.55
    /// The height of the whole stack, to turn a drag of the divider into a share of it.
    @State private var TotalHeight: CGFloat = 0
    /// The height the panel under the list actually has, which can be more than its share when it needs the room.
    @State private var LowerHeight: CGFloat = 0

    var body: some View
    {
        ControlStackLayout(ListFraction: ListFraction)
        {
            FilterTreeView(Root: FilterTreeData, Selection: $Selection)
            PanelDivider(Size: LowerSize, Direction: .vertical, MinSize: 0, MaxSize: .infinity)
            OptionView(Selection: $Selection, SourceName: SourceName, FilterName: FilterName, RenderTime: RenderTime, ImageSize: ImageSize,
                       SourceImage: SourceImage, SourceHistogram: SourceHistogram)
                // If the window is too short even for its least height, it is cut off rather than drawn over the list.
                .clipped()
                .onGeometryChange(for: CGFloat.self)
                {
                    $0.size.height
                }
                action:
                {
                    LowerHeight = $0
                }
        }
        .onGeometryChange(for: CGFloat.self)
        {
            $0.size.height
        }
        action:
        {
            TotalHeight = $0
        }
    }

    /// The divider drags the panel under the list, from the height it has now; the list's share is worked out from that.
    private var LowerSize: Binding<CGFloat>
    {
        Binding(get: { LowerHeight },
                set:
                {
                    Lower in
                    guard TotalHeight > 0 else
                    {
                        return
                    }
                    ListFraction = min(max(1 - Lower / TotalHeight, 0.1), 0.9)
                })
    }
}

#Preview
{
    @Previewable @State var Selected: FilterSelection? = nil
    ControlStack(Selection: $Selected)
}
