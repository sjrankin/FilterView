//
//  SettingsPages.swift
//  FilterView
//
//  Created by Claude/Stuart Rankin on 11/3/26.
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

/// The pages of the settings dialog, in the order the bar on its left lists them. A new page is a new case here and a view in
/// `SettingsView`.
enum SettingsPages: String, CaseIterable, Identifiable
{
    /// The image view of the main window.
    case Image = "Image"
    /// How files are read.
    case Files = "Files"

    var id: String
    {
        rawValue
    }

    /// The short text under the glyph in the bar.
    var Title: String
    {
        rawValue
    }

    /// The SF Symbol shown in the bar.
    var Glyph: String
    {
        switch self
        {
            case .Image: return "photo"
            case .Files: return "doc"
        }
    }
}
