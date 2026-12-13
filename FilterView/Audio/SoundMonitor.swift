//
//  SoundMonitor.swift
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
import Observation

/// Follows the sound the Mac is playing while something shows it, keeping `SoundLevelStore` up to date.
@Observable @MainActor
final class SoundMonitor
{
    static let Shared = SoundMonitor()

    /// How long there is no sound before saying so.
    static let QuietBeforeSaying = Duration.seconds(3)
    /// Times each second the levels are worked out, and pictures drawn with them.
    static let Rate = 30

    /// Why the Mac's sound cannot be heard, if it cannot.
    private(set) var Failure: String? = nil
    /// True when nothing has been heard for a while, which is also how a refusal of permission looks.
    private(set) var IsSilent = false

    /// Listens until the task is cancelled. Does nothing on other than macOS.
    func Run() async
    {
        #if os(macOS)
        Failure = nil
        IsSilent = false
        let Tap = SystemAudioTap()
        defer
        {
            Tap.Stop()
            SoundLevelStore.Shared.Current = .Silence
        }
        do
        {
            try Tap.Start()
        }
        catch
        {
            Failure = (error as? FilterException)?.Message ?? error.localizedDescription
            return
        }
        var Analyzer = SoundAnalyzer()
        var Heard = ContinuousClock.now
        var Last = ContinuousClock.now
        while !Task.isCancelled
        {
            let Now = ContinuousClock.now
            let Samples = Tap.Samples()
            SoundLevelStore.Shared.Current = Analyzer.Analyze(Samples, SampleRate: Tap.SampleRate,
                                                              Elapsed: Float((Now - Last) / .seconds(1)))
            Last = Now
            if Samples.contains(where: {abs($0) > 0.0005})
            {
                Heard = Now
            }
            let Quiet = Now - Heard > SoundMonitor.QuietBeforeSaying
            if IsSilent != Quiet
            {
                IsSilent = Quiet
            }
            try? await Task.sleep(for: .milliseconds(1000 / SoundMonitor.Rate))
        }
        #endif
    }
}
