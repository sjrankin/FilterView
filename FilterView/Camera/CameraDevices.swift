//
//  CameraDevices.swift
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
import AVFoundation
import Observation

/// The cameras that are connected now. The list follows cameras being plugged in and out.
@Observable @MainActor
final class CameraDevices
{
    static let Shared = CameraDevices()

    private(set) var Choices = [CameraChoice]()

    private init()
    {
        Reload()
        for Name in [AVCaptureDevice.wasConnectedNotification, AVCaptureDevice.wasDisconnectedNotification]
        {
            Task
            {
                [weak self] in
                for await _ in NotificationCenter.default.notifications(named: Name).map({_ in ()})
                {
                    self?.Reload()
                }
            }
        }
    }

    private func Reload()
    {
        #if os(macOS)
        let Kinds: [AVCaptureDevice.DeviceType] = [.builtInWideAngleCamera, .external, .continuityCamera, .deskViewCamera]
        #else
        let Kinds: [AVCaptureDevice.DeviceType] = [.builtInWideAngleCamera, .external]
        #endif
        Choices = AVCaptureDevice.DiscoverySession(deviceTypes: Kinds, mediaType: .video, position: .unspecified).devices
            .map{CameraChoice(id: $0.uniqueID, Name: $0.localizedName)}
    }
}
