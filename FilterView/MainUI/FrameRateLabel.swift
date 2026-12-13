//
//  FrameRateLabel.swift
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

import SwiftUI

/// The frames-per-second readout, refreshed twice a second.
struct FrameRateLabel: View
{
    var body: some View
    {
        TimelineView(.periodic(from: .now, by: 0.5))
        {
            _ in
            Text("\(FrameRateMeter.Shared.Rate()) FPS")
                .monospacedDigit()
                .foregroundStyle(.white)
                .padding(6)
                .background(.black.opacity(0.6), in: .rect(cornerRadius: 6))
                .padding(8)
        }
        .allowsHitTesting(false)
    }
}
