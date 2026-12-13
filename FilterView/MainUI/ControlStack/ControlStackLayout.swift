//
//  ControlStackLayout.swift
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

/// Stacks the filter list, the divider under it, and the panel under that (image information, histogram, options).
///
/// The list gets `ListFraction` of the height, but never so much that the panel under it gets less than the least it needs to show
/// its contents without them running into each other: the list gives up room first, down to `MinListHeight`. Expects exactly three
/// subviews, in that order.
struct ControlStackLayout: Layout
{
    /// The share of the height the filter list gets when the panel under it has room to spare.
    var ListFraction: CGFloat
    /// The list is never made shorter than this to make room for the panel.
    var MinListHeight: CGFloat = 100

    /// The heights of the list, divider and lower panel for a total height.
    /// - Parameter Total: The height to share out.
    /// - Parameter Width: The width they are laid out in.
    /// - Parameter Subviews: The list, the divider and the lower panel.
    /// - Returns: The three heights.
    static func Heights(Total: CGFloat, Width: CGFloat?, Subviews: Subviews, ListFraction: CGFloat,
                        MinListHeight: CGFloat) -> (List: CGFloat, Divider: CGFloat, Lower: CGFloat)
    {
        let Divider = Subviews[1].sizeThatFits(.unspecified).height
        // Proposing no height at all gets the least height the panel can be laid out in.
        let LowerMinimum = Subviews[2].sizeThatFits(ProposedViewSize(width: Width, height: 0)).height
        return Share(Total: Total, Divider: Divider, LowerMinimum: LowerMinimum, ListFraction: ListFraction,
                     MinListHeight: MinListHeight)
    }

    /// Shares out a height: the list gets its fraction, or less if the lower panel needs it, but not less than `MinListHeight`.
    /// Kept apart from the views so it can be tested.
    /// - Parameter Total: The height to share out.
    /// - Parameter Divider: The divider's height.
    /// - Parameter LowerMinimum: The least height the lower panel needs.
    /// - Returns: The heights of the list, divider and lower panel.
    static func Share(Total: CGFloat, Divider: CGFloat, LowerMinimum: CGFloat, ListFraction: CGFloat,
                      MinListHeight: CGFloat) -> (List: CGFloat, Divider: CGFloat, Lower: CGFloat)
    {
        let Available = max(Total - Divider, 0)
        var List = min(Available * ListFraction, Available - LowerMinimum)
        List = max(List, min(MinListHeight, Available))
        return (List, Divider, Available - List)
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize
    {
        let Divider = subviews[1].sizeThatFits(.unspecified).height
        let LowerMinimum = subviews[2].sizeThatFits(ProposedViewSize(width: proposal.width, height: 0)).height
        // Never less than the list's least height and everything the panel needs; otherwise whatever is offered.
        let Minimum = MinListHeight + Divider + LowerMinimum
        let Height = max(proposal.height ?? Minimum, Minimum)
        let Width = proposal.width ?? subviews.map{$0.sizeThatFits(.unspecified).width}.max() ?? 0
        return CGSize(width: Width, height: Height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ())
    {
        let Sizes = Self.Heights(Total: bounds.height, Width: bounds.width, Subviews: subviews, ListFraction: ListFraction,
                                 MinListHeight: MinListHeight)
        var Y = bounds.minY
        for (Index, Height) in [Sizes.List, Sizes.Divider, Sizes.Lower].enumerated()
        {
            subviews[Index].place(at: CGPoint(x: bounds.minX, y: Y), anchor: .topLeading,
                                  proposal: ProposedViewSize(width: bounds.width, height: Height))
            Y += Height
        }
    }
}
