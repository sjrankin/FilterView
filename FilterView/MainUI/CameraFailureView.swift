//
//  CameraFailureView.swift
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
#if os(iOS)
import UIKit
#endif

/// Says why the camera did not start, and offers to try again or to open the system's settings, where access is given.
struct CameraFailureView: View
{
    var Message: String
    var OnRetry: () -> Void
    @Environment(\.openURL) private var OpenURL

    private var SettingsURL: URL?
    {
        #if os(macOS)
        URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Camera")
        #else
        URL(string: UIApplication.openSettingsURLString)
        #endif
    }

    var body: some View
    {
        ContentUnavailableView
        {
            Label("Camera Unavailable", systemImage: "video.slash")
        }
        description:
        {
            Text("\(Message). Camera access for FilterView is allowed in the system's privacy settings.")
        }
        actions:
        {
            Button("Try Again", systemImage: "arrow.clockwise", action: OnRetry)
            if let SettingsURL
            {
                Button("Open Settings", systemImage: "gearshape")
                {
                    OpenURL(SettingsURL)
                }
            }
        }
    }
}
