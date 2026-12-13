//
//  LaunchOptions.swift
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

/// The options BumpCamG takes on its command line, for starting with a picture and 3D settings, and saving a shot of the result:
/// `--image=PATH --shape=NAME --height=MODE --invert-height --columns=N --mode=NAME --orbit=YAW,PITCH --shot=PATH --shot-ui
/// --delay=SECONDS`. The App Sandbox limits `--image` and `--shot` to places the app may use.
struct LaunchOptions: Equatable
{
    var ImagePath: String? = nil
    var ShotPath: String? = nil
    /// True to save the whole window rather than the picture.
    var ShotWithControls = false
    /// Seconds to wait before the shot.
    var Delay = 1.5
    /// The 3D Grid's options given on the command line.
    var Relief = [String: String]()

    /// True if no option that does anything was given.
    var IsEmpty: Bool
    {
        ImagePath == nil && ShotPath == nil && Relief.isEmpty
    }

    /// True if the 3D Grid should be chosen.
    var UsesRelief: Bool
    {
        !Relief.isEmpty || ShotPath != nil
    }

    /// - Parameter Arguments: The command line. Anything not recognized is ignored.
    init(Arguments: [String])
    {
        for Argument in Arguments where Argument.hasPrefix("--")
        {
            let Parts = Argument.dropFirst(2).split(separator: "=", maxSplits: 1).map(String.init)
            guard let Name = Parts.first else
            {
                continue
            }
            let Value = Parts.count > 1 ? Parts[1] : ""
            switch Name
            {
                case "image" where !Value.isEmpty:
                    ImagePath = Value

                case "shot" where !Value.isEmpty:
                    ShotPath = Value

                case "shot-ui":
                    ShotWithControls = true

                case "delay":
                    Delay = max(Double(Value) ?? Delay, 0)

                case "shape":
                    Relief["SHAPE"] = ReliefShape.allCases.first{$0.rawValue.localizedCaseInsensitiveCompare(Value) == .orderedSame}?.rawValue

                case "height":
                    Relief["HEIGHTFROM"] = ReliefHeightModes(rawValue: Value.uppercased())?.rawValue

                case "invert-height":
                    Relief["INVERT"] = "true"

                case "columns":
                    Relief["COLUMNS"] = Int(Value).map{"\($0)"}

                case "mode":
                    Relief["COLORMODE"] = ReliefColorModes(rawValue: Value.uppercased())?.rawValue

                case "orbit":
                    let Angles = Value.split(separator: ",").compactMap{Double($0)}
                    if Angles.count == 2
                    {
                        Relief["YAW"] = "\(Angles[0])"
                        Relief["PITCH"] = "\(Angles[1])"
                    }

                default:
                    break
            }
        }
    }
}
