//
//  SVGExportStatus.swift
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

/// The status line of the Save as SVG sheet: the file size, a note that the SVG is being made again, or what went wrong. It is
/// always two lines tall, whatever it says, so the sheet does not change size.
struct SVGExportStatus: View
{
    /// The size of the SVG last made, in bytes, or `nil` if there is none yet.
    let Size: Int?
    /// True while the SVG is being made again.
    let IsWorking: Bool
    /// What went wrong, if anything.
    let Problem: String?

    var body: some View
    {
        HStack(alignment: .firstTextBaseline)
        {
            if let Problem
            {
                Text(Problem)
                    .foregroundStyle(.red)
            }
            else if let Size
            {
                Text("File size: \(Size.formatted(.byteCount(style: .file)))")
                    .foregroundStyle(IsWorking ? .tertiary : .secondary)
            }
            else
            {
                Text("Making the SVG…")
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .lineLimit(2, reservesSpace: true)
    }
}
