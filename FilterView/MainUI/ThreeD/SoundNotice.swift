//
//  SoundNotice.swift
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

/// Says why heights are not moving with the sound.
struct SoundNotice: View
{
    var Failure: String?
    @Environment(\.openURL) private var OpenURL

    var body: some View
    {
        VStack(alignment: .leading)
        {
            Text(Failure ?? "No sound is coming from the Mac. Play something.")
            if Failure == nil
            {
                Text("If something is playing, allow FilterView under System Audio Recording in the privacy settings.")
                    .font(.caption)
            }
            if let Settings = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_ScreenCapture")
            {
                Button("Open Settings", systemImage: "gearshape")
                {
                    OpenURL(Settings)
                }
                .buttonStyle(.bordered)
            }
        }
        .foregroundStyle(.white)
        .padding()
        .background(.black.opacity(0.7), in: .rect(cornerRadius: 8))
        .environment(\.colorScheme, .dark)
        .padding()
    }
}
